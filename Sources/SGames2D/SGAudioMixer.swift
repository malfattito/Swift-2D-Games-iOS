/***********************************************************************
*Name: SGAudioMixer
*Description: adds up every voice sounding at the moment and hands the
*             result to one AVAudioEngine output, opened once on a queue of
*             its own. Playing is putting a voice on the list, stopping is
*             taking it off: nothing here touches the sound card, so play()
*             never holds a frame. An AVAudioPlayer per copy, the road before
*             this one, held the main thread for 7 ms on average and up to
*             60 under a burst of shots. Each voice has its own volume, side
*             and pitch, and a loop joins its last sample to its first.
*
*             The control side is the main thread; render() runs on the audio
*             thread. Between them there is one unfair lock, held for a few
*             assignments on one side and one block of sums on the other.
*             The voices live in a fixed table of plain values: the audio
*             thread allocates nothing and touches no object.
*Author: Silvano Malfatti
************************************************************************/

import AVFoundation
import Foundation
import os

public final class SGAudioMixer
{
	public static let shared = SGAudioMixer()

	public static let maxVoices = 64
	public static let minRate = 0.25
	public static let maxRate = 4.0
	static let forever = -1

	//O que um comeco pede; a voz solta (`detached`) nao segue o volume nem o
	//tom do som que a criou, so o volume geral
	struct Start
	{
		var owner: ObjectIdentifier
		var level: Float = 1
		var main: Float = 1
		var pan: Float = 0
		var rate = 1.0
		var repeats = 0
		var detached = false
		//Vozes presas ao mesmo som, alem das quais a mais antiga da lugar
		var limit = SGAudioMixer.maxVoices
	}

	private struct Slot
	{
		var id: UInt64 = 0
		var data: UnsafePointer<Int16>?
		var frames = 0
		var position = 0.0
		var rate = 1.0
		var repeats = 0
		var owner: ObjectIdentifier?
		var detached = false
		var paused = false
		//Pediu para parar: soa mais um bloco, ate o silencio, e a vaga abre
		var ending = false
		//Ja soou algum bloco? Quem para antes disso sai sem ruido nenhum
		var heard = false
		var level: Float = 1
		var main: Float = 1
		var pan: Float = 0
		//O ganho em que o ultimo bloco terminou; o proximo parte dele
		var left: Float = 0
		var right: Float = 0

		//Lados de potencia constante: quem passa pelo meio nao enfraquece
		var targetLeft: Float { return ending || paused ? 0 : level * main * (1 - pan).squareRoot() }
		var isSilent: Bool { return !heard || (left == 0 && right == 0) }
		var targetRight: Float { return ending || paused ? 0 : level * main * (1 + pan).squareRoot() }
	}

	private let slots: UnsafeMutablePointer<Slot>
	private let lock: UnsafeMutablePointer<os_unfair_lock>
	private var nextId: UInt64 = 1

	//Quem segura as amostras de cada vaga; so a thread principal mexe aqui
	private var held = [SGAudioSamples?](repeating: nil, count: SGAudioMixer.maxVoices)
	private var output: SGAudioOutput?
	private var silentClock = 0.0

	/***********************************************************
	*Name: SGAudioMixer
	*Description: with `usesDevice` false nothing is opened and time passes
	*             only through update(dt) or render(): for tests and tools.
	*             SG_AUDIO=off in the environment does the same.
	*Parameters: Bool
	*Return: None
	************************************************************/
	public init(usesDevice: Bool = true)
	{
		slots = .allocate(capacity: SGAudioMixer.maxVoices)
		slots.initialize(repeating: Slot(), count: SGAudioMixer.maxVoices)
		lock = .allocate(capacity: 1)
		lock.initialize(to: os_unfair_lock())

		if usesDevice && ProcessInfo.processInfo.environment["SG_AUDIO"] != "off"
		{
			output = SGAudioOutput { [unowned self] in self.render($0, $1, frames: $2) }
		}
	}

	deinit
	{
		output?.close()
		slots.deallocate()
		lock.deallocate()
	}

	private func locked<T>(_ body: () -> T) -> T
	{
		os_unfair_lock_lock(lock)
		defer { os_unfair_lock_unlock(lock) }
		return body()
	}

	// ---- controle (thread principal) ------------------------------------------

	//Abre a saida sem esperar: chamado na carga do primeiro som, para que os
	//160 ms da abertura nao caiam no primeiro play()
	public func warmUp() { output?.open() }

	//Segundo plano e interrupcao: a placa para e as vozes ficam onde estao
	public func suspend() { output?.pause() }
	public func wake() { output?.resume() }

	/***********************************************************
	*Name: start
	*Description: puts one more voice on the list. With the table full the
	*             oldest voice that is not a loop gives way.
	*Parameters: SGAudioSamples, Start
	*Return: UInt64 (the voice, 0 when there was no room)
	************************************************************/
	func start(_ samples: SGAudioSamples, _ request: Start) -> UInt64
	{
		warmUp()
		collect()

		let index: Int? = locked
		{
			let attached = activeSlots { $0.owner == request.owner && !$0.detached }
			if !request.detached && attached.count >= request.limit, let oldest = attached.first
			{
				slots[oldest].ending = true
			}

			guard let free = (0 ..< SGAudioMixer.maxVoices).first(where: { slots[$0].id == 0 && held[$0] == nil })
				?? activeSlots({ $0.repeats == 0 }).first
			else
			{
				return nil
			}

			var slot = Slot()
			slot.id = nextId
			slot.data = UnsafePointer(samples.data)
			slot.frames = samples.frames
			slot.owner = request.owner
			slot.repeats = request.repeats
			slot.detached = request.detached
			slot.level = max(0, request.level)
			slot.main = request.main
			slot.pan = min(1, max(-1, request.pan))
			slot.rate = SGAudioMixer.clampRate(request.rate)
			//O ataque sai inteiro: so mudanca de volume e parada tem rampa
			slot.left = slot.targetLeft
			slot.right = slot.targetRight
			slots[free] = slot
			nextId += 1
			return free
		}

		guard let index = index else { return 0 }
		held[index] = samples
		return nextId - 1
	}

	static func clampRate(_ rate: Double) -> Double
	{
		return min(maxRate, max(minRate, rate))
	}

	//As vagas soando que servem, da mais antiga para a mais nova
	private func activeSlots(_ matches: (Slot) -> Bool) -> [Int]
	{
		return (0 ..< SGAudioMixer.maxVoices)
			.filter { slots[$0].id != 0 && !slots[$0].ending && matches(slots[$0]) }
			.sorted { slots[$0].id < slots[$1].id }
	}

	private func change(where matches: (Slot) -> Bool, _ body: (inout Slot) -> Void)
	{
		locked
		{
			for index in 0 ..< SGAudioMixer.maxVoices where slots[index].id != 0 && matches(slots[index])
			{
				body(&slots[index])
			}
		}
	}

	func setVoice(_ id: UInt64, level: Float, pan: Float)
	{
		change(where: { $0.id == id }, { $0.level = max(0, level); $0.pan = min(1, max(-1, pan)) })
	}

	func setVoice(_ id: UInt64, rate: Double)
	{
		change(where: { $0.id == id }, { $0.rate = SGAudioMixer.clampRate(rate) })
	}

	func setVoice(_ id: UInt64, repeats: Int)
	{
		change(where: { $0.id == id }, { $0.repeats = repeats })
	}

	func setVoice(_ id: UInt64, paused: Bool)
	{
		change(where: { $0.id == id }, { $0.paused = paused })
	}

	func stopVoice(_ id: UInt64)
	{
		change(where: { $0.id == id }, { $0.ending = true })
	}

	func setSound(_ owner: ObjectIdentifier, level: Float, rate: Double)
	{
		change(where: { $0.owner == owner && !$0.detached }, { $0.level = level; $0.rate = SGAudioMixer.clampRate(rate) })
	}

	func setSound(_ owner: ObjectIdentifier, main: Float)
	{
		change(where: { $0.owner == owner }, { $0.main = main })
	}

	func setSound(_ owner: ObjectIdentifier, paused: Bool)
	{
		change(where: { $0.owner == owner }, { $0.paused = paused })
	}

	//Todas as vozes do som, as soltas tambem
	func stopSound(_ owner: ObjectIdentifier)
	{
		change(where: { $0.owner == owner }, { $0.ending = true })
	}

	func isPlaying(_ id: UInt64) -> Bool
	{
		return locked { !activeSlots { $0.id == id && !$0.paused }.isEmpty }
	}

	func isPlaying(_ owner: ObjectIdentifier) -> Bool
	{
		return locked { !activeSlots { $0.owner == owner && !$0.paused }.isEmpty }
	}

	public var voiceCount: Int { return locked { activeSlots { _ in true }.count } }

	/***********************************************************
	*Name: update
	*Description: once per step. Lets go of the samples of voices that ended
	*             and, on a machine with no output, makes time pass all the
	*             same: a scene waiting for a sound to end must not wait for
	*             ever.
	*Parameters: TimeInterval
	*Return: none
	************************************************************/
	public func update(_ dt: TimeInterval)
	{
		if output == nil || output?.isUnavailable == true
		{
			silentClock += dt * SGAudioSamples.rate
			let frames = Int(silentClock)
			silentClock -= Double(frames)
			advanceSilently(frames)
		}
		collect()
	}

	private func advanceSilently(_ frames: Int)
	{
		guard frames > 0 else { return }
		var left = [Float](repeating: 0, count: frames)
		var right = [Float](repeating: 0, count: frames)
		left.withUnsafeMutableBufferPointer
		{
			l in right.withUnsafeMutableBufferPointer { r in _ = render(l.baseAddress!, r.baseAddress!, frames: frames) }
		}
	}

	private func collect()
	{
		//As amostras sao soltas fora do lock: liberar memoria pode demorar
		var ended: [SGAudioSamples] = []
		locked
		{
			for index in 0 ..< SGAudioMixer.maxVoices where slots[index].id == 0
			{
				if let samples = held[index] { ended.append(samples) }
				held[index] = nil
			}
		}
		ended.removeAll()
	}

	// ---- soma (thread de audio) ---------------------------------------------------

	/***********************************************************
	*Name: render
	*Description: writes the next `frames` frames of the mix. Public so that
	*             a test or a tool can hear without a sound card.
	*Parameters: UnsafeMutablePointer<Float>, UnsafeMutablePointer<Float>, Int
	*Return: Bool (false when there was nothing to hear)
	************************************************************/
	@discardableResult
	public func render(_ left: UnsafeMutablePointer<Float>, _ right: UnsafeMutablePointer<Float>, frames: Int) -> Bool
	{
		left.update(repeating: 0, count: frames)
		right.update(repeating: 0, count: frames)

		os_unfair_lock_lock(lock)
		var heard = false
		for index in 0 ..< SGAudioMixer.maxVoices where slots[index].id != 0
		{
			if slots[index].isSilent && slots[index].ending
			{
				slots[index] = Slot()
				continue
			}
			//Pausada, soa mais um bloco ate o silencio e espera ali
			if slots[index].isSilent && slots[index].paused { continue }
			heard = true
			SGAudioMixer.add(&slots[index], left, right, frames)
		}
		os_unfair_lock_unlock(lock)

		if heard
		{
			for frame in 0 ..< frames
			{
				left[frame] = min(1, max(-1, left[frame]))
				right[frame] = min(1, max(-1, right[frame]))
			}
		}
		return heard
	}

	private static func add(_ slot: inout Slot, _ left: UnsafeMutablePointer<Float>, _ right: UnsafeMutablePointer<Float>, _ frames: Int)
	{
		guard let data = slot.data, frames > 0 else { return }

		let count = slot.frames
		let length = Double(count)
		let rate = slot.rate
		var position = slot.position
		var repeats = slot.repeats
		var gainLeft = slot.left
		var gainRight = slot.right
		//Do ganho anterior ao novo ao longo do bloco, ou o degrau estala
		let targetLeft = slot.targetLeft
		let targetRight = slot.targetRight
		let stepLeft = (targetLeft - gainLeft) / Float(frames)
		let stepRight = (targetRight - gainRight) / Float(frames)
		let scale: Float = 1 / 32768
		var finished = false

		for frame in 0 ..< frames
		{
			if position >= length
			{
				if repeats == 0
				{
					finished = true
					break
				}
				if repeats > 0 { repeats -= 1 }
				position = position.truncatingRemainder(dividingBy: length)
			}

			let before = Int(position)
			//Num laco, a vizinha da ultima amostra e a primeira
			let after = before + 1 < count ? before + 1 : (repeats == 0 ? before : 0)
			let part = Float(position - Double(before))

			gainLeft += stepLeft
			gainRight += stepRight
			left[frame] += (Float(data[before * 2]) * (1 - part) + Float(data[after * 2]) * part) * scale * gainLeft
			right[frame] += (Float(data[before * 2 + 1]) * (1 - part) + Float(data[after * 2 + 1]) * part) * scale * gainRight
			position += rate
		}

		if finished || slot.ending
		{
			slot = Slot()
			return
		}
		slot.heard = true
		slot.position = position
		slot.repeats = repeats
		slot.left = targetLeft
		slot.right = targetRight
	}
}

/***********************************************************************
*Name: SGAudioOutput
*Description: the AVAudioEngine behind the mixer. Opening it takes some
*             160 ms, so every call goes to a serial queue and the game
*             never waits. When the device changes (headphones, another
*             rate) the engine stops by itself and is started again.
*Author: Silvano Malfatti
************************************************************************/
final class SGAudioOutput
{
	typealias Render = (UnsafeMutablePointer<Float>, UnsafeMutablePointer<Float>, Int) -> Bool

	private let queue = DispatchQueue(label: "sgames2d.audio.output", qos: .userInitiated)
	private let stateLock = NSLock()
	private let render: Render
	private var engine: AVAudioEngine?
	private var observer: NSObjectProtocol?
	private var requested = false
	private var suspended = false
	private var unavailable = false

	init(render: @escaping Render)
	{
		self.render = render
	}

	//Sem placa de som, ou ela recusou abrir
	var isUnavailable: Bool
	{
		stateLock.lock()
		defer { stateLock.unlock() }
		return unavailable
	}

	private func setUnavailable(_ value: Bool)
	{
		stateLock.lock()
		unavailable = value
		stateLock.unlock()
	}

	//Barato depois da primeira vez: chamado a cada comeco de voz
	func open()
	{
		if requested { return }
		requested = true
		queue.async { [weak self] in self?.build() }
	}

	func pause()
	{
		queue.async
		{
			[weak self] in
			self?.suspended = true
			self?.engine?.pause()
		}
	}

	func resume()
	{
		queue.async
		{
			[weak self] in
			self?.suspended = false
			self?.run()
		}
	}

	//Espera a fila: depois daqui a thread de audio nao chama mais o render
	func close()
	{
		queue.sync
		{
			if let observer = observer { NotificationCenter.default.removeObserver(observer) }
			engine?.stop()
			engine = nil
		}
	}

	private func build()
	{
		let engine = AVAudioEngine()
		//Sem dispositivo o formato vem vazio, e ligar os nos com ele e uma
		//excecao, nao um erro
		let hardware = engine.outputNode.outputFormat(forBus: 0)
		guard hardware.sampleRate > 0, hardware.channelCount > 0,
		      let format = AVAudioFormat(standardFormatWithSampleRate: SGAudioSamples.rate, channels: 2)
		else
		{
			SGLog.warning("SGAudioOutput: nenhuma saida de audio; o jogo segue mudo")
			setUnavailable(true)
			return
		}

		let render = self.render
		let source = AVAudioSourceNode(format: format)
		{
			silence, _, frameCount, buffers in
			let list = UnsafeMutableAudioBufferListPointer(buffers)
			guard list.count >= 2,
			      let left = list[0].mData?.assumingMemoryBound(to: Float.self),
			      let right = list[1].mData?.assumingMemoryBound(to: Float.self)
			else
			{
				return noErr
			}
			silence.pointee = ObjCBool(!render(left, right, Int(frameCount)))
			return noErr
		}
		engine.attach(source)
		engine.connect(source, to: engine.mainMixerNode, format: format)
		self.engine = engine

		observer = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil)
		{
			[weak self] _ in self?.queue.async { self?.run() }
		}
		run()
	}

	private func run()
	{
		guard let engine = engine, !suspended, !engine.isRunning else { return }
		do
		{
			engine.prepare()
			try engine.start()
			setUnavailable(false)
		}
		catch
		{
			SGLog.warning("SGAudioOutput: a saida de audio nao abriu: \(error.localizedDescription)")
			setUnavailable(true)
		}
	}
}

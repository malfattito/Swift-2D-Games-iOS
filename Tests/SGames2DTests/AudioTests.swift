//O misturador ouvido sem placa de som: vozes que se somam, lado, tom, laco
//sem emenda, limite por som, paradas sem estalo, volumes gerais, pre-carga
//fora da thread principal e a musica sem emenda.

import AVFoundation
import XCTest
@testable import SGames2D

private final class CenaComSons: SGLevel
{
	var sons: [URL] = []
	var trilhas: [URL] = []
	var duracaoAoEntrar = 0.0
	override func preloadSounds() -> [URL] { return sons }
	override func preloadGaplessMusic() -> [URL] { return trilhas }
	override func initScene() { duracaoAoEntrar = loadSound(sons.first).duration }
}

final class AudioTests: XCTestCase
{
	private var mixer = SGAudioMixer(usesDevice: false)
	private var left: [Float] = []
	private var right: [Float] = []

	override func setUp()
	{
		mixer = SGAudioMixer(usesDevice: false)
	}

	private func hear(_ frames: Int)
	{
		left = [Float](repeating: 9, count: frames)
		right = left
		mixer.render(&left, &right, frames: frames)
	}

	private func constant(_ value: Float, frames: Int) -> SGAudioSamples
	{
		let word = Int16(value * 32767)
		return SGAudioSamples(frames: frames) { _ in (word, word) }
	}

	private func effect(_ samples: SGAudioSamples, voices: Int = SGSoundEffect.VOICES) -> SGSoundEffect
	{
		return SGSoundEffect(name: "teste", samples: samples, voices: voices, mixer: mixer)
	}

	private func tempWav(_ name: String, rate: Double, channels: AVAudioChannelCount, seconds: Double) throws -> URL
	{
		let url = FileManager.default.temporaryDirectory.appendingPathComponent("sg_audio_\(name).wav")
		try? FileManager.default.removeItem(at: url)
		let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: rate, channels: channels))
		let count = AVAudioFrameCount(rate * seconds)
		let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count))
		buffer.frameLength = count
		for c in 0 ..< Int(channels)
		{
			let data = try XCTUnwrap(buffer.floatChannelData)[c]
			for i in 0 ..< Int(count) { data[i] = Float(sin(2 * .pi * 440 * Double(i) / rate)) * 0.5 }
		}
		try AVAudioFile(forWriting: url, settings: format.settings).write(from: buffer)
		return url
	}

	// ---- soma -----------------------------------------------------------------

	func testVozesSeSomamENaoSeCortam()
	{
		let shot = effect(constant(0.2, frames: 1000))
		shot.play()
		shot.play()
		hear(100)
		XCTAssertEqual(left[50], 0.4, accuracy: 0.001)
		XCTAssertEqual(right[50], 0.4, accuracy: 0.001)

		for _ in 0 ..< 6 { effect(constant(0.5, frames: 10)).play() }
		hear(1000)
		XCTAssertEqual(left.max() ?? 0, 0.4, accuracy: 0.001, "um efeito descartado cala as proprias vozes")
		XCTAssertFalse(shot.isPlaying, "acabaram as amostras")
		hear(10)
		XCTAssertEqual(left, [Float](repeating: 0, count: 10))
	}

	func testSomaNaoPassaDoTeto()
	{
		let loud = effect(constant(0.9, frames: 1000))
		for _ in 0 ..< 4 { loud.play() }
		hear(100)
		XCTAssertEqual(left.max(), 1)
	}

	func testAMaisAntigaDaLugarPassadoOLimite()
	{
		let shot = effect(constant(0.1, frames: 100_000), voices: 3)
		for _ in 0 ..< 10 { shot.play() }
		hear(256)
		XCTAssertEqual(mixer.voiceCount, 3)
		hear(256)
		XCTAssertEqual(left[200], 0.3, accuracy: 0.002)
	}

	func testMesaCheiaNaoDerrubaOLaco()
	{
		let engine = effect(constant(0.01, frames: 100))
		engine.loop()
		let shot = effect(constant(0.01, frames: 1_000_000), voices: 1000)
		for _ in 0 ..< 200 { shot.play() }
		XCTAssertEqual(mixer.voiceCount, SGAudioMixer.maxVoices)
		XCTAssertTrue(engine.isPlaying)
	}

	// ---- laco e tom ---------------------------------------------------------------

	func testLacoEmendaAUltimaAmostraNaPrimeira()
	{
		//Uma onda que cabe inteira em 100 amostras: a emenda nao pode saltar
		let wave = SGAudioSamples(frames: 100)
		{
			let angle: Double = 2 * Double.pi * Double($0) / 100
			let v = Int16(sin(angle) * 16000)
			return (v, v)
		}
		let loop = effect(wave)
		loop.setRate(1.37)
		loop.loop()
		hear(5000)
		let largest = zip(left, left.dropFirst()).map { abs($0 - $1) }.max() ?? 1
		let slope: Double = 2 * Double.pi * 1.37 / 100
		XCTAssertLessThan(largest, Float(slope * 0.49), "nenhum degrau maior que a inclinacao da onda")
		XCTAssertTrue(loop.isPlaying)
		loop.loop()
		hear(256)
		XCTAssertEqual(mixer.voiceCount, 1, "loop() de novo recomeca, nao empilha")
	}

	func testTomDobradoTocaNaMetadeDoTempo()
	{
		let sound = effect(constant(0.5, frames: 1000))
		sound.setRate(2)
		sound.play()
		hear(1000)
		XCTAssertEqual(left.filter { $0 > 0.4 }.count, 500)
		sound.setRate(100)
		XCTAssertEqual(sound.getRate(), SGAudioMixer.maxRate)
	}

	// ---- vozes soltas ------------------------------------------------------------------

	func testVozSoltaTemVolumeLadoETomProprios() throws
	{
		let motor = effect(constant(0.5, frames: 100))
		motor.setVolume(10)
		let a = try XCTUnwrap(motor.loopVoice(volume: 50))
		let b = try XCTUnwrap(motor.loopVoice(volume: 50, pan: -1))
		hear(100)
		XCTAssertEqual(left[99], 0.25 + 0.25 * Float(2).squareRoot(), accuracy: 0.002)
		XCTAssertEqual(right[99], 0.25, accuracy: 0.002, "a da esquerda nao soa a direita")

		motor.setVolume(100)
		b.stop()
		hear(100)
		hear(100)
		XCTAssertEqual(left[99], 0.25, accuracy: 0.002, "o volume do som nao mexe na voz solta")
		XCTAssertTrue(a.isPlaying)
		XCTAssertFalse(b.isPlaying)
		b.setVolume(100)   //uma voz que acabou: nada acontece
		a.setPan(1)
		hear(100)
		hear(100)
		XCTAssertEqual(left[99], 0, accuracy: 0.001)
		motor.invalidate()
		hear(100)
		XCTAssertFalse(a.isPlaying, "quem liberou o som calou as vozes dele")
	}

	func testMudancaDeVolumeEParadaNaoEstalam()
	{
		let sound = effect(constant(0.8, frames: 100_000))
		sound.play()
		hear(256)
		func biggestStep() -> Float { return zip(left, left.dropFirst()).map { abs($0 - $1) }.max() ?? 1 }
		sound.setVolume(0)
		hear(256)
		XCTAssertLessThan(biggestStep(), 0.01)
		sound.setVolume(100)
		hear(256)
		sound.stop()
		hear(256)
		XCTAssertLessThan(biggestStep(), 0.01)
		XCTAssertEqual(left[255], 0, accuracy: 0.001)
	}

	// ---- leitura ------------------------------------------------------------------------

	func testLeituraConverteTaxaECanais() throws
	{
		for (rate, channels) in [(22050.0, AVAudioChannelCount(1)), (48000, 2), (44100, 1)]
		{
			let samples = try XCTUnwrap(SGAudioSamples.decode(tempWav("r\(Int(rate))", rate: rate, channels: channels, seconds: 0.5)))
			XCTAssertEqual(samples.duration, 0.5, accuracy: 0.001)
			var crossings = 0
			for i in 1 ..< samples.frames where samples.data[i * 2] >= 0 && samples.data[i * 2 - 2] < 0 { crossings += 1 }
			XCTAssertEqual(Double(crossings), 220, accuracy: 1.5, "440 Hz continuam 440 Hz")
			XCTAssertEqual(samples.data[2000], samples.data[2001], "mono vai para os dois lados")
		}
		XCTAssertNil(SGAudioSamples.decode(URL(fileURLWithPath: "/dev/null/x.wav")))
	}

	// ---- servico --------------------------------------------------------------------------

	func testVolumesGeraisSeMultiplicam() throws
	{
		let audio = SGAVAudioService(mixer: mixer)
		let url = try tempWav("vol", rate: 44100, channels: 1, seconds: 1)
		let sound = audio.loadSound(url)
		let voice = sound.loopVoice(volume: 100)
		sound.play()
		audio.mainVolume = 0.5
		audio.effectsVolume = 0.5
		hear(4410)
		hear(4410)
		XCTAssertEqual(left.max() ?? 0, 0.25, accuracy: 0.01, "duas vozes de 0,5 a um quarto")
		XCTAssertNotNil(voice)
	}

	func testPausaDoAppSeguraEDepoisContinuaOuCala() throws
	{
		let audio = SGAVAudioService(mixer: mixer)
		let sound = audio.loadSound(try tempWav("pausa", rate: 44100, channels: 1, seconds: 1))
		sound.loop()
		audio.pauseAll()
		hear(1000)
		XCTAssertEqual(left.max(), 0)
		audio.resumeAll()
		hear(1000)
		XCTAssertGreaterThan(left.max() ?? 0, 0.4)
		audio.pauseAll()
		audio.resumeAll(resumePlayback: false)
		hear(1000)
		XCTAssertFalse(sound.isPlaying)
	}

	func testSemPlacaOTempoPassaEOSomAcaba()
	{
		let audio = SGAVAudioService(mixer: mixer)
		let sound = effect(constant(0.5, frames: 22050))
		sound.play()
		for _ in 0 ..< 20 { audio.update(1.0 / 60) }
		XCTAssertTrue(sound.isPlaying)
		for _ in 0 ..< 20 { audio.update(1.0 / 60) }
		XCTAssertFalse(sound.isPlaying)
	}

	func testMusicaSemEmendaRepeteDaMemoria() throws
	{
		let audio = SGAVAudioService(mixer: mixer)
		let url = try tempWav("trilha", rate: 44100, channels: 2, seconds: 0.1)
		let music = try XCTUnwrap(audio.loadMusic(url, gapless: true))
		XCTAssertTrue(music.isGapless)
		music.setNumberOfLoops(1)
		music.play()
		hear(4410 + 2205)
		XCTAssertTrue(music.isPlaying(), "ainda na segunda volta")
		let largest = zip(left, left.dropFirst()).map { abs($0 - $1) }.max() ?? 1
		XCTAssertLessThan(largest, 0.035, "440 Hz a meia escala: nenhum buraco na emenda")
		hear(4410)
		XCTAssertFalse(music.isPlaying())

		music.setNumberOfLoops(-1)
		music.play()
		music.pause()
		hear(100)
		XCTAssertEqual(left.max(), 0)
		music.resume()
		hear(100)
		XCTAssertTrue(music.isPlaying())
		music.fade(to: 0, duration: 0.05, thenStop: true)
		for _ in 0 ..< 5 { audio.update(1.0 / 60) }
		XCTAssertFalse(music.isPlaying())
	}

	func testCenaPreCarregaSonsEOsSeguraEnquantoVive() throws
	{
		let audio = SGAVAudioService(mixer: mixer)
		let engine = SGEngine(width: 320, height: 180, offscreen: true,
		                      services: SGEngineServices(audio: audio, storage: SGMemoryKeyValueStore()))
		let first = CenaComSons(), second = CenaComSons()
		let shared = try tempWav("comum", rate: 44100, channels: 1, seconds: 0.25)
		let track = try tempWav("fundo", rate: 44100, channels: 1, seconds: 0.25)
		first.sons = [shared]
		second.sons = [shared]
		second.trilhas = [track]
		engine.scenes.registerInstance("a", first)
		engine.scenes.registerInstance("b", second)

		engine.start(with: "a")
		XCTAssertTrue(engine.scenes.isLoading, "decodifica fora da thread principal")
		awaitLoading(engine)
		engine.tick(1.0 / 60)
		XCTAssertEqual(first.duracaoAoEntrar, 0.25, accuracy: 0.001)
		XCTAssertEqual(audio.referenceCount(shared), 2, "o manifesto e o loadSound da cena")
		let handle = audio.loadSound(shared)
		audio.releaseSound(shared)

		engine.scenes.switchTo("b")
		awaitLoading(engine)
		engine.tick(1.0 / 60)
		XCTAssertTrue(handle.isValid, "o som que as duas usam nao foi descartado na troca")
		XCTAssertEqual(audio.referenceCount(track), 1)
		XCTAssertEqual(audio.referenceCount(shared), 2)
	}

	//Quem chama play() e a thread do jogo: 300 tiros cabem folgados num quadro
	func testComecarSonsNaoSeguraOJogo()
	{
		let shot = effect(constant(0.1, frames: 44100))
		let start = Date()
		for _ in 0 ..< 300 { shot.play() }
		XCTAssertLessThan(Date().timeIntervalSince(start), 0.05)
	}
}

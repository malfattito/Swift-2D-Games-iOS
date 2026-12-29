/***********************************************************************
*Name: SGSoundEffect
*Description: short sound with several overlapping copies, or a track meant
*             to loop. The samples live in memory and playing is asking the
*             mixer for a voice, so play(), loop() and stop() return at
*             once.
*Author: Silvano Malfatti
*Date: 01/05/20
************************************************************************/

import Foundation

public final class SGSoundEffect
{
	public static let VOICES = 6
	public static let SINGLE_VOICE = 1

	private let soundName: String
	private let voices: Int
	private let mixer: SGAudioMixer
	private var samples: SGAudioSamples?
	private var volume: Float = 1
	private var rate = 1.0

	//Volume geral do servico, multiplicado pelo do efeito
	public var mainVolume: Float = 1
	{
		didSet { mixer.setSound(ObjectIdentifier(self), main: mainVolume) }
	}

	//Liberado pelo servico: vira um efeito mudo, sem quebrar quem o guardou
	public private(set) var isValid = true

	/***********************************************************
	*Name: SGSoundEffect
	*Description: decodes the sound. A missing file makes a mute effect:
	*             play() does nothing and the scene goes on.
	*Parameters: URL?, Int
	*Return: none
	************************************************************/
	public convenience init(_ url: URL?, _ voices: Int = SGSoundEffect.VOICES, mixer: SGAudioMixer = .shared)
	{
		self.init(name: url?.path ?? "", samples: url.flatMap { SGAudioSamples.decode($0) }, voices: voices, mixer: mixer)
	}

	init(name: String, samples: SGAudioSamples?, voices: Int, mixer: SGAudioMixer)
	{
		soundName = name
		self.samples = samples
		self.voices = max(1, voices)
		self.mixer = mixer
		if samples != nil { mixer.warmUp() }
	}

	deinit
	{
		mixer.stopSound(ObjectIdentifier(self))
	}

	public func getSoundName() -> String { return soundName }

	public var duration: TimeInterval { return samples?.duration ?? 0 }

	public var isPlaying: Bool { return mixer.isPlaying(ObjectIdentifier(self)) }

	/***********************************************************
	*Name: setVolume
	*Description: volume as a 0..100 percentage, matching the game code. It
	*             applies to what is already sounding too.
	*Parameters: Float
	*Return: none
	************************************************************/
	public func setVolume(_ percent: Float)
	{
		volume = max(0, min(1, percent / 100.0))
		mixer.setSound(ObjectIdentifier(self), level: volume, rate: rate)
	}

	/***********************************************************
	*Name: setRate
	*Description: the pitch, as the reading step of the samples: 1 as
	*             written, 2 an octave above, 0.5 an octave below. It applies
	*             to what is already sounding, which is what lets a sound
	*             follow something of the game, like an engine its revs. Past
	*             some twice the pitch a sample goes thin.
	*Parameters: Double
	*Return: none
	************************************************************/
	public func setRate(_ value: Double)
	{
		rate = SGAudioMixer.clampRate(value)
		mixer.setSound(ObjectIdentifier(self), level: volume, rate: rate)
	}

	public func getRate() -> Double { return rate }

	//Uma copia a mais, por cima das que soam; passado o limite de vozes a
	//mais antiga da lugar
	public func play()
	{
		start(repeats: 0, limit: voices)
	}

	//Do comeco e sozinho: uma trilha nunca se sobrepoe a si mesma
	public func loop()
	{
		stop()
		start(repeats: SGAudioMixer.forever, limit: 1)
	}

	private func start(repeats: Int, limit: Int)
	{
		guard let samples = samples else { return }
		_ = mixer.start(samples, .init(owner: ObjectIdentifier(self), level: volume, main: mainVolume,
		                               rate: rate, repeats: repeats, limit: limit))
	}

	/***********************************************************
	*Name: playVoice / loopVoice
	*Description: one more voice of this sound with a volume (0 to 100), a
	*             pitch and a side (-1 to 1) of its own, and the handle to
	*             change them. nil when there is no sound to play.
	*Parameters: Float, Double, Float
	*Return: SGVoice?
	************************************************************/
	@discardableResult
	public func playVoice(volume: Float = 100, rate: Double = 1, pan: Float = 0) -> SGVoice?
	{
		return voice(volume, rate, pan, repeats: 0)
	}

	public func loopVoice(volume: Float = 100, rate: Double = 1, pan: Float = 0) -> SGVoice?
	{
		return voice(volume, rate, pan, repeats: SGAudioMixer.forever)
	}

	private func voice(_ volume: Float, _ rate: Double, _ pan: Float, repeats: Int) -> SGVoice?
	{
		guard let samples = samples else { return nil }
		let percent = min(100, max(0, volume))
		let id = mixer.start(samples, .init(owner: ObjectIdentifier(self), level: percent / 100, main: mainVolume,
		                                    pan: pan, rate: rate, repeats: repeats, detached: true))
		guard id != 0 else { return nil }
		return SGVoice(mixer: mixer, id: id, volume: percent, pan: min(1, max(-1, pan)), rate: SGAudioMixer.clampRate(rate))
	}

	//O ultimo dono soltou: cala tudo e descarta as amostras; play() vira no-op
	public func invalidate()
	{
		mixer.stopSound(ObjectIdentifier(self))
		samples = nil
		isValid = false
	}

	//Cala todas as copias deste som, as vozes soltas tambem
	public func stop()
	{
		mixer.stopSound(ObjectIdentifier(self))
	}

	//Pausa/retoma pelo motor (segundo plano, interrupcao)
	func pauseIfPlaying()
	{
		mixer.setSound(ObjectIdentifier(self), paused: true)
	}

	func resumeIfPaused(_ play: Bool = true)
	{
		if play { mixer.setSound(ObjectIdentifier(self), paused: false) }
		else { mixer.stopSound(ObjectIdentifier(self)) }
	}
}

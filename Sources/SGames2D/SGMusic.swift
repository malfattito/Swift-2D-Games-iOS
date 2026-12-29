/***********************************************************************
*Name: SGMusic
*Description: a music track. Streamed from the file by default; gapless,
*             it is decoded whole into memory and repeated by the mixer,
*             which joins the last sample to the first: a streaming player
*             leaves a hole at the seam of a short loop. Gapless costs some
*             10 MB a minute, so it is for the twenty seconds of a menu
*             theme, not for a soundtrack.
*Author: Silvano Malfatti
*Date: 01/05/20
************************************************************************/

import AVFoundation
import Foundation

// O JGMusic do Java embrulhava a pilha JavaZOOM para MP3/OGG. Na Apple o MP3 e
// nativo, entao SGMusic e um envelope fino sobre o AVAudioPlayer, mantendo a
// API com forma de AVAudioPlayer do iOS: setNumberOfLoops(-1) toca para sempre.
// (OGG nao e nativo na Apple, mas o jogo so usa MP3 e WAV.)
public final class SGMusic
{
	private let musicName: String
	private var player: AVAudioPlayer?
	private var pausedBySystem = false

	//Sem emenda: as amostras, o misturador e a voz que soa agora
	private var samples: SGAudioSamples?
	private let mixer: SGAudioMixer?
	private var voice: UInt64 = 0
	private var isHeld = false
	private var repeats = 0

	private var volume: Float = 1

	//Volume geral do servico, multiplicado pelo da musica
	public var mainVolume: Float = 1
	{
		didSet { applyVolume() }
	}

	public private(set) var isValid = true

	//Fade em curso: alvo, velocidade e o que fazer ao chegar
	private var fadeTarget: Float?
	private var fadePerSecond: Float = 0
	private var stopAfterFade = false

	private init(url: URL, player: AVAudioPlayer?)
	{
		musicName = url.path
		self.player = player
		mixer = nil
	}

	private init(url: URL, samples: SGAudioSamples, mixer: SGAudioMixer)
	{
		musicName = url.path
		self.samples = samples
		self.mixer = mixer
	}

	deinit
	{
		mixer?.stopVoice(voice)
	}

	/***********************************************************
	*Name: initWithContentsOfURL
	*Description: factory that loads the track, or nil if it cannot be read
	*Parameters: URL
	*Return: SGMusic?
	************************************************************/
	public static func initWithContentsOfURL(_ url: URL) -> SGMusic?
	{
		guard let player = try? AVAudioPlayer(contentsOf: url) else
		{
			return nil
		}

		player.prepareToPlay()
		return SGMusic(url: url, player: player)
	}

	//A mesma trilha tocada pela memoria, sem emenda no laco
	static func gapless(_ url: URL, mixer: SGAudioMixer, samples: SGAudioSamples? = nil) -> SGMusic?
	{
		guard let samples = samples ?? SGAudioSamples.decode(url) else { return nil }
		mixer.warmUp()
		return SGMusic(url: url, samples: samples, mixer: mixer)
	}

	public var isGapless: Bool { return mixer != nil }

	private func applyVolume()
	{
		player?.volume = volume * mainVolume
		mixer?.setVoice(voice, level: volume * mainVolume, pan: 0)
	}

	public func getMusicName() -> String { return musicName }

	//-1 repete para sempre, 0 toca uma vez
	public func setNumberOfLoops(_ loops: Int)
	{
		repeats = loops
		player?.numberOfLoops = loops
		mixer?.setVoice(voice, repeats: loops)
	}

	public func getNumberOfLoops() -> Int { return repeats }

	public func setVolume(_ volume: Float)
	{
		self.volume = min(1, max(0, volume))
		applyVolume()
	}

	public func getVolume() -> Float { return volume }

	//Leva o volume ao alvo em `duration` segundos de jogo; com stop, para no fim
	public func fade(to target: Float, duration: TimeInterval, thenStop: Bool = false)
	{
		let clamped = min(1, max(0, target))
		guard duration > 0 else
		{
			setVolume(clamped)
			if thenStop { stop() }
			return
		}
		fadeTarget = clamped
		fadePerSecond = abs(clamped - volume) / Float(duration)
		stopAfterFade = thenStop
	}

	public var isFading: Bool { return fadeTarget != nil }

	//Avancado pelo servico a cada passo
	func updateFade(_ dt: TimeInterval)
	{
		guard let target = fadeTarget else { return }
		let step = fadePerSecond * Float(dt)
		let next = volume < target ? min(target, volume + step) : max(target, volume - step)
		setVolume(next)
		if next == target
		{
			fadeTarget = nil
			if stopAfterFade { stop() }
		}
	}

	public func invalidate()
	{
		stop()
		player = nil
		samples = nil
		isValid = false
	}

	public func isPlaying() -> Bool
	{
		return player?.isPlaying ?? mixer?.isPlaying(voice) ?? false
	}

	//Do comeco, sempre
	public func play()
	{
		player?.currentTime = 0
		player?.play()

		guard let mixer = mixer, let samples = samples else { return }
		mixer.stopVoice(voice)
		isHeld = false
		voice = mixer.start(samples, .init(owner: ObjectIdentifier(self), level: volume * mainVolume, repeats: repeats, detached: true))
	}

	public func stop()
	{
		player?.stop()
		player?.currentTime = 0
		mixer?.stopVoice(voice)
	}

	public func pause()
	{
		player?.pause()
		mixer?.setVoice(voice, paused: true)
		isHeld = true
	}

	//Continua de onde pause() deixou
	public func resume()
	{
		guard isHeld else { return }
		isHeld = false
		player?.play()
		mixer?.setVoice(voice, paused: false)
	}

	//Pausa/retoma pelo motor (segundo plano, interrupcao): so volta a tocar o
	//que estava tocando quando pausou
	func pauseIfPlaying()
	{
		guard isPlaying() else { return }
		player?.pause()
		mixer?.setVoice(voice, paused: true)
		pausedBySystem = true
	}

	func resumeIfPaused(_ play: Bool = true)
	{
		guard pausedBySystem else { return }
		pausedBySystem = false
		if play
		{
			player?.play()
			mixer?.setVoice(voice, paused: false)
		}
		else
		{
			mixer?.stopVoice(voice)
		}
	}
}

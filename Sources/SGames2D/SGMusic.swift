/***********************************************************************
*Name: SGMusic
*Description: streamed music track (MP3), iOS AVAudioPlayer-shaped API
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
	private var volume: Float = 1

	//Volume geral do servico, multiplicado pelo da musica
	public var mainVolume: Float = 1
	{
		didSet { player?.volume = volume * mainVolume }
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

	public func getMusicName() -> String { return musicName }

	public func setNumberOfLoops(_ loops: Int) { player?.numberOfLoops = loops }
	public func getNumberOfLoops() -> Int { return player?.numberOfLoops ?? 0 }

	public func setVolume(_ volume: Float)
	{
		self.volume = min(1, max(0, volume))
		player?.volume = self.volume * mainVolume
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
		isValid = false
	}

	public func isPlaying() -> Bool { return player?.isPlaying ?? false }

	public func play()
	{
		player?.currentTime = 0
		player?.play()
	}

	public func stop()
	{
		player?.stop()
		player?.currentTime = 0
	}

	public func pause() { player?.pause() }

	//Pausa/retoma pelo motor (segundo plano, interrupcao): so volta a tocar o
	//que estava tocando quando pausou
	func pauseIfPlaying()
	{
		guard let player = player, player.isPlaying else { return }
		player.pause()
		pausedBySystem = true
	}

	func resumeIfPaused(_ play: Bool = true)
	{
		guard pausedBySystem else { return }
		pausedBySystem = false
		if play { player?.play() }
	}
}

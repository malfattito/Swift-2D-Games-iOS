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
	private let player: AVAudioPlayer?
	private var pausedBySystem = false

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

	public func setVolume(_ volume: Float) { player?.volume = volume }
	public func getVolume() -> Float { return player?.volume ?? 0 }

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

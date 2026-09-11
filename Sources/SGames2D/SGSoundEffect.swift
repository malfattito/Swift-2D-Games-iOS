/***********************************************************************
*Name: SGSoundEffect
*Description: short sound with several overlapping copies
*Author: Silvano Malfatti
*Date: 01/05/20
************************************************************************/

import AVFoundation
import Foundation

// Efeito curto. Como no Java, mantem varias copias do som e as entrega em
// rodizio, para que tiros repetidos se sobreponham em vez de se cortarem. Um
// "track" (SINGLE_VOICE) tem uma unica copia, para um som longo que so faz
// loop e nunca se sobrepoe. No lugar do javax.sound, AVAudioPlayer.
public final class SGSoundEffect
{
	public static let VOICES = 6
	public static let SINGLE_VOICE = 1

	private let soundName: String
	private var players: [AVAudioPlayer] = []
	private var nextVoice = 0
	private var volume: Float = 1.0
	private var pausedBySystem: [AVAudioPlayer] = []

	//Volume geral do servico, multiplicado pelo do efeito
	public var mainVolume: Float = 1.0
	{
		didSet { for player in players { player.volume = volume * mainVolume } }
	}

	//Liberado pelo servico: vira um efeito mudo, sem quebrar quem o guardou
	public private(set) var isValid = true

	/***********************************************************
	*Name: SGSoundEffect
	*Description: loads the sound into `voices` independent players
	*Parameters: URL?, Int
	*Return: none
	************************************************************/
	public init(_ url: URL?, _ voices: Int = SGSoundEffect.VOICES)
	{
		soundName = url?.path ?? ""

		guard let url = url else
		{
			//Efeito mudo: play() nao quebra a cena
			return
		}

		for _ in 0 ..< max(1, voices)
		{
			if let player = try? AVAudioPlayer(contentsOf: url)
			{
				player.prepareToPlay()
				players.append(player)
			}
		}
	}

	public func getSoundName() -> String { return soundName }

	/***********************************************************
	*Name: setVolume
	*Description: volume as a 0..100 percentage, matching the game code
	*Parameters: Float
	*Return: none
	************************************************************/
	public func setVolume(_ percent: Float)
	{
		volume = max(0, min(1, percent / 100.0))
		for player in players
		{
			player.volume = volume * mainVolume
		}
	}

	/***********************************************************
	*Name: play
	*Description: plays the next free copy in turn, so repeated calls overlap
	*Parameters: none
	*Return: none
	************************************************************/
	public func play()
	{
		if players.isEmpty
		{
			return
		}

		let player = players[nextVoice]
		nextVoice = (nextVoice + 1) % players.count

		player.numberOfLoops = 0
		player.volume = volume * mainVolume
		player.currentTime = 0
		player.play()
	}

	/***********************************************************
	*Name: loop
	*Description: plays the first copy for as long as it is not stopped
	*Parameters: none
	*Return: none
	************************************************************/
	public func loop()
	{
		guard let player = players.first else
		{
			return
		}

		player.numberOfLoops = -1
		player.volume = volume * mainVolume
		player.currentTime = 0
		player.play()
	}

	//O ultimo dono soltou: para e descarta os players; play() vira no-op
	public func invalidate()
	{
		stop()
		players.removeAll()
		isValid = false
	}

	public func stop()
	{
		for player in players
		{
			player.stop()
			player.currentTime = 0
		}
		pausedBySystem.removeAll()
	}

	//Pausa/retoma pelo motor (segundo plano, interrupcao). Importa para os
	//efeitos em loop (motor do aviao); um tiro curto simplesmente recomeca.
	func pauseIfPlaying()
	{
		pausedBySystem = players.filter { $0.isPlaying }
		for player in pausedBySystem { player.pause() }
	}

	func resumeIfPaused(_ play: Bool = true)
	{
		if play
		{
			for player in pausedBySystem { player.play() }
		}
		pausedBySystem.removeAll()
	}
}

/***********************************************************************
*Name: SGSoundManager
*Description: caches the sounds and musics of the game
*Author: Silvano Malfatti
*Date: 01/05/20
************************************************************************/

import Foundation

public enum SGSoundManager
{
	private static var soundEffects: [SGSoundEffect] = []
	private static var musics: [SGMusic] = []

	//As listas sao montadas pela thread do laco (troca de cena) e percorridas
	//tambem pela thread principal (interrupcao da sessao de audio), dai o lock.
	//pauseDepth deixa pauseAll/resumeAll aninharem: pausa do app + interrupcao.
	private static let lock = NSLock()
	private static var pauseDepth = 0

	/***********************************************************
	*Name: loadSoundEffect
	*Description: load a sound effect or recycle its reference
	*Parameters: URL?
	*Return: SGSoundEffect
	************************************************************/
	@discardableResult
	public static func loadSoundEffect(_ url: URL?) -> SGSoundEffect
	{
		guard let url = url else
		{
			//Efeito mudo em vez de nil: a cena que chamar play() nao quebra
			return SGSoundEffect(nil)
		}

		lock.lock(); defer { lock.unlock() }

		for sound in soundEffects where sound.getSoundName() == url.path
		{
			return sound
		}

		let sound = SGSoundEffect(url)
		soundEffects.append(sound)
		return sound
	}

	/***********************************************************
	*Name: loadTrack
	*Description: load a long sound meant to be looped, with a single copy
	*Parameters: URL?
	*Return: SGSoundEffect
	************************************************************/
	@discardableResult
	public static func loadTrack(_ url: URL?) -> SGSoundEffect
	{
		guard let url = url else
		{
			return SGSoundEffect(nil)
		}

		lock.lock(); defer { lock.unlock() }

		for sound in soundEffects where sound.getSoundName() == url.path
		{
			return sound
		}

		let track = SGSoundEffect(url, SGSoundEffect.SINGLE_VOICE)
		soundEffects.append(track)
		return track
	}

	/***********************************************************
	*Name: loadMusic
	*Description: load a music or recycle its reference
	*Parameters: URL?
	*Return: SGMusic?
	************************************************************/
	@discardableResult
	public static func loadMusic(_ url: URL?) -> SGMusic?
	{
		guard let url = url else
		{
			return nil
		}

		lock.lock(); defer { lock.unlock() }

		for music in musics where music.getMusicName() == url.path
		{
			return music
		}

		guard let music = SGMusic.initWithContentsOfURL(url) else
		{
			return nil
		}

		musics.append(music)
		return music
	}

	public static func free()
	{
		lock.lock(); defer { lock.unlock() }

		for music in musics { music.stop() }
		musics.removeAll()

		for sound in soundEffects { sound.stop() }
		soundEffects.removeAll()
	}

	/***********************************************************
	*Name: pauseAll / resumeAll
	*Description: silence everything that is playing (app to the background,
	*             phone call) and bring back exactly what was playing. Nested:
	*             two pauses need two resumes, so a call that arrives while the
	*             app is already in the background does not restart the music
	*             before the app is back.
	*Parameters: none
	*Return: none
	************************************************************/
	public static func pauseAll()
	{
		lock.lock(); defer { lock.unlock() }

		pauseDepth += 1
		if pauseDepth > 1 { return }

		for music in musics { music.pauseIfPlaying() }
		for sound in soundEffects { sound.pauseIfPlaying() }
	}

	public static func resumeAll(resumePlayback: Bool = true)
	{
		lock.lock(); defer { lock.unlock() }

		guard pauseDepth > 0 else { return }
		pauseDepth -= 1
		if pauseDepth > 0 { return }

		for music in musics { music.resumeIfPaused(resumePlayback) }
		for sound in soundEffects { sound.resumeIfPaused(resumePlayback) }
	}
}

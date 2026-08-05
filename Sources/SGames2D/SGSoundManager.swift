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
		for music in musics { music.stop() }
		musics.removeAll()

		for sound in soundEffects { sound.stop() }
		soundEffects.removeAll()
	}
}

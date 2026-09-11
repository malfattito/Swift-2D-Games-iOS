/***********************************************************************
*Name: SGSoundManager
*Description: the Java-era static facade over SGAVAudioService.default,
*             kept for old call sites. New code takes engine.services.audio
*             or the SGLevel helpers loadSound/loadMusic, which release the
*             references when the scene is freed.
*Author: Silvano Malfatti
*Date: 01/05/20
************************************************************************/

import Foundation

public enum SGSoundManager
{
	@discardableResult
	public static func loadSoundEffect(_ url: URL?) -> SGSoundEffect
	{
		return SGAVAudioService.default.loadSound(url)
	}

	@discardableResult
	public static func loadTrack(_ url: URL?) -> SGSoundEffect
	{
		return SGAVAudioService.default.loadTrack(url)
	}

	@discardableResult
	public static func loadMusic(_ url: URL?) -> SGMusic?
	{
		return SGAVAudioService.default.loadMusic(url)
	}

	public static func free()
	{
		SGAVAudioService.default.dispose()
	}

	public static func pauseAll()
	{
		SGAVAudioService.default.pauseAll()
	}

	public static func resumeAll(resumePlayback: Bool = true)
	{
		SGAVAudioService.default.resumeAll(resumePlayback: resumePlayback)
	}
}

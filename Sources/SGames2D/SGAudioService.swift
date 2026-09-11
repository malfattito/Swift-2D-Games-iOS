/***********************************************************************
*Name: SGAudioService / SGAVAudioService
*Description: sounds and music behind a service: one handle per path,
*             counted per reference (a scene loads on enter and releases on
*             free; when the last owner lets go the players are dropped and
*             the handle turns silent instead of throwing), master volume,
*             pause/resume for the app and interruptions, and music fades
*             advanced by the engine each step. SGSoundManager stays as a
*             static facade over the default instance.
*Author: Silvano Malfatti
************************************************************************/

import Foundation

public protocol SGAudioService: AnyObject
{
	func loadSound(_ url: URL?, voices: Int) -> SGSoundEffect
	func loadMusic(_ url: URL?) -> SGMusic?
	func releaseSound(_ url: URL)
	func releaseMusic(_ url: URL)
	func referenceCount(_ url: URL) -> Int
	var mainVolume: Float { get set }
	func pauseAll()
	func resumeAll(resumePlayback: Bool)
	func update(_ dt: TimeInterval)
	func stopAll()
	func dispose()
}

extension SGAudioService
{
	public func loadSound(_ url: URL?) -> SGSoundEffect { return loadSound(url, voices: SGSoundEffect.VOICES) }
	public func loadTrack(_ url: URL?) -> SGSoundEffect { return loadSound(url, voices: SGSoundEffect.SINGLE_VOICE) }
	public func resumeAll() { resumeAll(resumePlayback: true) }
}

public final class SGAVAudioService: SGAudioService
{
	public static let `default` = SGAVAudioService()

	private var sounds: [String: SGSoundEffect] = [:]
	private var musics: [String: SGMusic] = [:]
	private var counts: [String: Int] = [:]
	private var pauseDepth = 0

	public init() {}

	public var mainVolume: Float = 1
	{
		didSet
		{
			mainVolume = min(1, max(0, mainVolume))
			for s in sounds.values { s.mainVolume = mainVolume }
			for m in musics.values { m.mainVolume = mainVolume }
		}
	}

	public var loadedCount: Int { return sounds.count + musics.count }

	public func loadSound(_ url: URL?, voices: Int) -> SGSoundEffect
	{
		guard let url = url else { return SGSoundEffect(nil) }
		let key = url.path
		if let existing = sounds[key]
		{
			counts[key, default: 0] += 1
			return existing
		}
		let sound = SGSoundEffect(url, voices)
		sound.mainVolume = mainVolume
		sounds[key] = sound
		counts[key] = 1
		return sound
	}

	public func loadMusic(_ url: URL?) -> SGMusic?
	{
		guard let url = url else { return nil }
		let key = url.path
		if let existing = musics[key]
		{
			counts[key, default: 0] += 1
			return existing
		}
		guard let music = SGMusic.initWithContentsOfURL(url) else { return nil }
		music.mainVolume = mainVolume
		musics[key] = music
		counts[key] = 1
		return music
	}

	public func releaseSound(_ url: URL)
	{
		let key = url.path
		guard let count = counts[key] else { return }
		if count <= 1
		{
			sounds[key]?.invalidate()
			sounds[key] = nil
			counts[key] = nil
		}
		else
		{
			counts[key] = count - 1
		}
	}

	public func releaseMusic(_ url: URL)
	{
		let key = url.path
		guard let count = counts[key] else { return }
		if count <= 1
		{
			musics[key]?.invalidate()
			musics[key] = nil
			counts[key] = nil
		}
		else
		{
			counts[key] = count - 1
		}
	}

	public func referenceCount(_ url: URL) -> Int
	{
		return counts[url.path] ?? 0
	}

	//pauseAll/resumeAll aninham: pausa do app + interrupcao da sessao
	public func pauseAll()
	{
		pauseDepth += 1
		if pauseDepth > 1 { return }
		for m in musics.values { m.pauseIfPlaying() }
		for s in sounds.values { s.pauseIfPlaying() }
	}

	public func resumeAll(resumePlayback: Bool)
	{
		guard pauseDepth > 0 else { return }
		pauseDepth -= 1
		if pauseDepth > 0 { return }
		for m in musics.values { m.resumeIfPaused(resumePlayback) }
		for s in sounds.values { s.resumeIfPaused(resumePlayback) }
	}

	public func update(_ dt: TimeInterval)
	{
		for m in musics.values { m.updateFade(dt) }
	}

	public func stopAll()
	{
		for m in musics.values { m.stop() }
		for s in sounds.values { s.stop() }
	}

	public func dispose()
	{
		stopAll()
		for m in musics.values { m.invalidate() }
		for s in sounds.values { s.invalidate() }
		musics.removeAll()
		sounds.removeAll()
		counts.removeAll()
	}
}

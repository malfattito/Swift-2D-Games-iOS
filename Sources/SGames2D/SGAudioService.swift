/***********************************************************************
*Name: SGAudioService / SGAVAudioService
*Description: sounds and music behind a service: one handle per path,
*             counted per reference (a scene loads on enter and releases on
*             free; when the last owner lets go the players are dropped and
*             the handle turns silent instead of throwing), master volume,
*             volumes for effects and for music, pause/resume for the app
*             and interruptions, and music fades advanced by the engine each
*             step. preload decodes off the main thread, for the manifest of
*             a scene. SGSoundManager stays as a static facade over the
*             default instance.
*Author: Silvano Malfatti
************************************************************************/

import Foundation

public protocol SGAudioService: AnyObject
{
	func loadSound(_ url: URL?, voices: Int) -> SGSoundEffect
	func loadMusic(_ url: URL?, gapless: Bool) -> SGMusic?
	func releaseSound(_ url: URL)
	func releaseMusic(_ url: URL)
	func referenceCount(_ url: URL) -> Int
	var mainVolume: Float { get set }
	var effectsVolume: Float { get set }
	var musicVolume: Float { get set }
	func preload(_ urls: [URL], progress: ((Int) -> Void)?, completion: @escaping () -> Void)
	func purgePreloaded()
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
	public func loadMusic(_ url: URL?) -> SGMusic? { return loadMusic(url, gapless: false) }
	public func resumeAll() { resumeAll(resumePlayback: true) }
}

public final class SGAVAudioService: SGAudioService
{
	public static let `default` = SGAVAudioService()

	private var sounds: [String: SGSoundEffect] = [:]
	private var musics: [String: SGMusic] = [:]
	private var counts: [String: Int] = [:]
	private var pauseDepth = 0
	private let mixer: SGAudioMixer

	//Decodificados pela pre-carga e ainda sem dono
	private var preloaded: [String: SGAudioSamples] = [:]
	private var preloading: [String: [() -> Void]] = [:]

	//Com SGAudioMixer(usesDevice: false) nada soa e o tempo passa por
	//update(dt): para os testes
	public init(mixer: SGAudioMixer = .shared)
	{
		self.mixer = mixer
	}

	public var mainVolume: Float = 1
	{
		didSet
		{
			mainVolume = min(1, max(0, mainVolume))
			applyVolumes()
		}
	}

	public var effectsVolume: Float = 1
	{
		didSet
		{
			effectsVolume = min(1, max(0, effectsVolume))
			applyVolumes()
		}
	}

	public var musicVolume: Float = 1
	{
		didSet
		{
			musicVolume = min(1, max(0, musicVolume))
			applyVolumes()
		}
	}

	private func applyVolumes()
	{
		for s in sounds.values { s.mainVolume = mainVolume * effectsVolume }
		for m in musics.values { m.mainVolume = mainVolume * musicVolume }
	}

	/***********************************************************
	*Name: preload
	*Description: decodes the files off the main thread and keeps the result
	*             until a loadSound (or a gapless loadMusic) claims it, so
	*             that loading inside a scene costs nothing. Progress and
	*             completion arrive on the main thread; with nothing to do
	*             the completion runs at once.
	*Parameters: [URL], ((Int) -> Void)?, () -> Void
	*Return: none
	************************************************************/
	public func preload(_ urls: [URL], progress: ((Int) -> Void)?, completion: @escaping () -> Void)
	{
		let missing = Set(urls.map { $0.path }).filter { sounds[$0] == nil && preloaded[$0] == nil }
		var left = missing.count
		if left == 0
		{
			completion()
			return
		}

		mixer.warmUp()
		let total = left
		for path in missing
		{
			let finish =
			{
				left -= 1
				progress?(total - left)
				if left == 0 { completion() }
			}

			//Duas pre-cargas do mesmo arquivo decodificam uma vez so
			if preloading[path] != nil
			{
				preloading[path]?.append(finish)
				continue
			}
			preloading[path] = [finish]
			DispatchQueue.global(qos: .userInitiated).async
			{
				let samples = SGAudioSamples.decode(URL(fileURLWithPath: path))
				DispatchQueue.main.async
				{
					self.preloaded[path] = samples
					let waiting = self.preloading.removeValue(forKey: path) ?? []
					for done in waiting { done() }
				}
			}
		}
	}

	//O que foi pre-carregado e ninguem pediu (uma troca de cena cancelada)
	public func purgePreloaded()
	{
		preloaded.removeAll()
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
		let samples = preloaded.removeValue(forKey: key) ?? SGAudioSamples.decode(url)
		let sound = SGSoundEffect(name: key, samples: samples, voices: voices, mixer: mixer)
		sound.mainVolume = mainVolume * effectsVolume
		sounds[key] = sound
		counts[key] = 1
		return sound
	}

	//Quem carrega primeiro decide se a trilha e sem emenda
	public func loadMusic(_ url: URL?, gapless: Bool) -> SGMusic?
	{
		guard let url = url else { return nil }
		let key = url.path
		if let existing = musics[key]
		{
			counts[key, default: 0] += 1
			return existing
		}
		let loaded = gapless
			? SGMusic.gapless(url, mixer: mixer, samples: preloaded.removeValue(forKey: key))
			: SGMusic.initWithContentsOfURL(url)
		guard let music = loaded else { return nil }
		music.mainVolume = mainVolume * musicVolume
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
		mixer.suspend()
	}

	public func resumeAll(resumePlayback: Bool)
	{
		guard pauseDepth > 0 else { return }
		pauseDepth -= 1
		if pauseDepth > 0 { return }
		for m in musics.values { m.resumeIfPaused(resumePlayback) }
		for s in sounds.values { s.resumeIfPaused(resumePlayback) }
		mixer.wake()
	}

	public func update(_ dt: TimeInterval)
	{
		for m in musics.values { m.updateFade(dt) }
		mixer.update(dt)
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
		preloaded.removeAll()
	}
}

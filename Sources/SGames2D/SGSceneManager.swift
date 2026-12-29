/***********************************************************************
*Name: SGSceneManager
*Description: registers scenes by key (as instances or lazy factories),
*             switches between them and keeps a stack for push/pop. A
*             switch is QUEUED: the scene that asked keeps running, the
*             target's images are decoded off the main thread (the engine
*             draws a loading bar meanwhile) and the change is applied at
*             the start of the next frame that finds it ready. On push the
*             camera is saved and the scene below is paused; pop restores
*             both. Mirrors the Dart SceneManager.
*Author: Silvano Malfatti
************************************************************************/

import Foundation

public final class SGSceneManager
{
	private unowned let engine: SGEngine

	private var factories: [SGSceneKey: () -> SGLevel] = [:]
	private var instances: [SGSceneKey: SGLevel] = [:]
	private var order: [SGSceneKey] = []

	public private(set) var current: SGLevel?
	public private(set) var currentKey: SGSceneKey?
	public private(set) var switchCount = 0

	private struct StackEntry
	{
		let key: SGSceneKey
		let level: SGLevel
		let camera: SGCameraState
	}

	private var stack: [StackEntry] = []

	private enum Mode { case replace, push }

	private final class Pending
	{
		let key: SGSceneKey
		let level: SGLevel
		let mode: Mode
		var ready = false
		var cancelled = false
		var loaded = 0
		var total = 0

		init(key: SGSceneKey, level: SGLevel, mode: Mode)
		{
			self.key = key; self.level = level; self.mode = mode
		}
	}

	private var pending: Pending?

	//Transicao em curso: escurece antes da troca e revela depois
	private enum TransitionPhase { case idle, out, `in` }
	private var transition = SGSceneTransition.none
	private var transitionPhase = TransitionPhase.idle
	private var transitionElapsed = 0.0
	public private(set) var overlayAlpha = 0.0
	public var overlayColor: SGColor { return transition.color }
	public var isTransitioning: Bool { return transitionPhase != .idle }

	//Ha uma troca pedida e ainda nao aplicada (carregando ou pronta)
	public var hasPending: Bool { return pending != nil }

	//Progresso da pre-carga em curso, para a barra de carregamento
	public var isLoading: Bool { return pending.map { !$0.ready } ?? false }
	public var loadProgress: Double
	{
		guard let p = pending, p.total > 0 else { return isLoading ? 0 : 1 }
		return Double(p.loaded) / Double(p.total)
	}
	public var onLoadProgress: ((Double) -> Void)?

	init(engine: SGEngine)
	{
		self.engine = engine
	}

	// ---- registro ---------------------------------------------------------------

	public func register(_ key: SGSceneKey, _ factory: @escaping () -> SGLevel)
	{
		factories[key] = factory
		if !order.contains(key) { order.append(key) }
	}

	public func registerInstance(_ key: SGSceneKey, _ level: SGLevel)
	{
		level.setGameManager(engine)
		instances[key] = level
		if !order.contains(key) { order.append(key) }
	}

	public var keys: [SGSceneKey] { return order }

	public func key(at index: Int) -> SGSceneKey?
	{
		guard index >= 0, index < order.count else { return nil }
		return order[index]
	}

	public func isRegistered(_ key: SGSceneKey) -> Bool
	{
		return instances[key] != nil || factories[key] != nil
	}

	//A instancia da cena, criada na primeira vez que e pedida
	public func instance(_ key: SGSceneKey) -> SGLevel?
	{
		if let level = instances[key] { return level }
		guard let factory = factories[key] else { return nil }
		let level = factory()
		level.setGameManager(engine)
		instances[key] = level
		return level
	}

	// ---- trocas ---------------------------------------------------------------

	//Troca a cena corrente (a pilha e esvaziada). Aplicada no proximo quadro,
	//ou no meio da transicao, se houver uma.
	public func switchTo(_ key: SGSceneKey, transition: SGSceneTransition = .none)
	{
		request(key, .replace, transition)
	}

	//Empilha: a cena corrente pausa e fica por baixo; a camera e salva
	public func push(_ key: SGSceneKey, transition: SGSceneTransition = .none)
	{
		request(key, .push, transition)
	}

	/***********************************************************
	*Name: update
	*Description: advances the transition by one step (called by the engine).
	*Parameters: TimeInterval
	*Return: none
	************************************************************/
	public func update(_ dt: TimeInterval)
	{
		let half = transition.duration / 2
		switch transitionPhase
		{
		case .idle:
			break
		case .out:
			transitionElapsed += dt
			overlayAlpha = half > 0 ? min(1, transitionElapsed / half) : 1
		case .in:
			transitionElapsed += dt
			overlayAlpha = half > 0 ? max(0, 1 - transitionElapsed / half) : 0
			if overlayAlpha == 0
			{
				transitionPhase = .idle
				transition = .none
			}
		}
	}

	public var canPop: Bool { return !stack.isEmpty }

	//Volta para a cena de baixo, retomando-a e restaurando a camera
	@discardableResult
	public func pop() -> Bool
	{
		guard let entry = stack.popLast() else { return false }

		pending?.cancelled = true
		pending = nil

		let leaving = current
		leaving?.onExit()
		leaving?.free()
		if let leaving = leaving { releaseAssets(leaving) }

		current = entry.level
		currentKey = entry.key
		engine.camera.restore(entry.camera)
		engine.touchScreen.reset()
		entry.level.onResume()
		switchCount += 1
		return true
	}

	private func request(_ key: SGSceneKey, _ mode: Mode, _ transition: SGSceneTransition)
	{
		guard let level = instance(key) else
		{
			SGLog.error("SGSceneManager: cena \(key) nao registrada")
			return
		}

		if let old = pending
		{
			SGLog.warning("SGSceneManager: pedido de \(key) substitui o de \(old.key) ainda pendente")
			old.cancelled = true
		}

		let p = Pending(key: key, level: level, mode: mode)
		pending = p
		startLoading(p)

		if transition != .none
		{
			self.transition = transition
			transitionPhase = .out
			transitionElapsed = 0
			overlayAlpha = 0
		}
	}

	private func startLoading(_ p: Pending)
	{
		let assets = engine.services.assets
		let urls = p.level.preloadImages().filter { assets.texture($0) == nil }
		let sounds = p.level.preloadSounds() + p.level.preloadGaplessMusic()
		p.total = urls.count + sounds.count

		guard p.total > 0 else
		{
			p.ready = true
			return
		}

		//Os servicos decodificam fora da thread principal e entregam nela;
		//imagens e sons ao mesmo tempo, e a cena espera os dois
		var images = 0
		var decoded = 0
		var waiting = 2
		let report =
		{
			[weak self] in
			p.loaded = images + decoded
			if let self = self { self.onLoadProgress?(self.loadProgress) }
		}
		let finish =
		{
			waiting -= 1
			if waiting == 0 { p.ready = true }
		}

		assets.preload(urls, progress: { loaded, _ in images = loaded; report() }, completion: finish)
		engine.services.audio.preload(sounds, progress: { decoded = $0; report() }, completion: finish)
	}

	//A cena segura uma referencia por imagem do seu manifesto enquanto esta
	//viva; ao sair, solta (o servico so descarta o que ninguem segura)
	private func retainAssets(_ level: SGLevel)
	{
		let audio = engine.services.audio
		for url in level.preloadImages() { engine.services.assets.retain(url) }
		for url in level.preloadSounds() { _ = audio.loadSound(url) }
		for url in level.preloadGaplessMusic() { _ = audio.loadMusic(url, gapless: true) }
		audio.purgePreloaded()
	}

	private func releaseAssets(_ level: SGLevel)
	{
		let audio = engine.services.audio
		for url in level.preloadImages() { engine.services.assets.release(url) }
		for url in level.preloadSounds() { audio.releaseSound(url) }
		for url in level.preloadGaplessMusic() { audio.releaseMusic(url) }
	}

	//Mudou o tier de qualidade: a cena corrente e as empilhadas ouvem
	public func notifyQualityChanged(_ settings: SGQualitySettings)
	{
		current?.onQualityChanged(settings)
		for entry in stack { entry.level.onQualityChanged(settings) }
	}

	/***********************************************************
	*Name: applyPending
	*Description: called by the engine at the start of a frame. Performs the
	*             queued switch or push once its preload is done: the old
	*             scene exits (and is freed on a plain switch, paused on a
	*             push), the camera is reset (or saved), the new scene is
	*             built (initScene) and entered.
	*Parameters: none
	*Return: Bool (a change happened)
	************************************************************/
	@discardableResult
	public func applyPending() -> Bool
	{
		guard let p = pending, p.ready, !p.cancelled else { return false }

		//Com transicao, a troca espera a tela ficar coberta (30 passos de 1/60
		//somam 0,4999...: a tolerancia evita esperar um passo a mais)
		if transitionPhase == .out && overlayAlpha < 1 - 1e-6
		{
			return false
		}
		pending = nil

		if transitionPhase == .out
		{
			transitionPhase = .in
			transitionElapsed = 0
		}

		let leaving = current

		//A nova segura antes de a velha soltar: o que as duas usam fica na
		//memoria em vez de ser descartado e lido de novo no meio da troca
		retainAssets(p.level)

		switch p.mode
		{
		case .replace:
			leaving?.onExit()
			leaving?.free()
			if let leaving = leaving { releaseAssets(leaving) }
			for entry in stack
			{
				entry.level.onExit()
				entry.level.free()
				releaseAssets(entry.level)
			}
			stack.removeAll()
			engine.camera.reset()

		case .push:
			if let leaving = leaving, let leavingKey = currentKey
			{
				leaving.onPause()
				stack.append(StackEntry(key: leavingKey, level: leaving, camera: engine.camera.save()))
			}
			engine.camera.reset()
		}

		current = p.level
		currentKey = p.key
		SGTimeManager.restart()
		engine.loop.reset()
		engine.touchScreen.reset()
		//Teclas ainda seguradas da cena anterior nao disparam na nova
		engine.input.suppressHeldKeys()

		p.level.initScene()
		p.level.onEnter()
		switchCount += 1
		return true
	}

	//A acao "voltar" (botao do sistema, ESC): a cena pode consumir; senao
	//desempilha; na raiz nao ha o que fazer
	@discardableResult
	public func handleBack() -> Bool
	{
		if current?.onBack() == true { return true }
		return pop()
	}

	public func pauseCurrent()
	{
		current?.onPause()
	}

	public func resumeCurrent()
	{
		current?.onResume()
	}

	public func dispose()
	{
		pending?.cancelled = true
		pending = nil
		current?.onExit()
		current?.free()
		if let current = current { releaseAssets(current) }
		for entry in stack
		{
			entry.level.onExit()
			entry.level.free()
			releaseAssets(entry.level)
		}
		stack.removeAll()
		current = nil
		currentKey = nil
	}
}

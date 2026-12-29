/***********************************************************************
*Name: SGEngine
*Description: class that controls all resources of the engine
*Author: Silvano Malfatti
*Date: 01/05/20
************************************************************************/

import CoreGraphics
import Foundation

// Motor. Desde a Fase 2 nao ha thread propria: o HOST chama tick(dt) uma vez
// por quadro da tela (no iOS, um CADisplayLink na thread principal; nos testes,
// stepOnce()). O tick transforma o tempo real em passos LOGICOS de tamanho fixo
// (SGGameLoop): cada passo faz scheduler -> execute() -> update() dos sprites;
// se ao menos um passo rodou, o quadro e desenhado (clearBackBuffer, render,
// presentFrame). Tudo na mesma thread: sem locks no core.
public final class SGEngine
{
	//Class attributes
	public var windowManager: SGWindowManager?
	//Entrada iOS-nativa: tela de toque/gestos e sensores de movimento
	public let touchScreen = SGTouchScreen()
	public let accelerometer = SGAccelerometer()
	public let gyroscope = SGGyroscope()

	//Entrada por ACOES (Fase 5): o host e as fontes escrevem em `input`, o
	//motor congela o snapshot por passo, as cenas leem por `inputMap`
	public let input = SGInputState()
	public var inputMap = SGInputMap.standard()
	public var inputSources: [SGInputSource] = []
	public var haptics: SGHaptics
	{
		get { return services.haptics }
		set { services.haptics = newValue }
	}
	public var snapshot: SGInputSnapshot { return input.snapshot }

	//A acao "voltar" global: a cena pode consumir (onBack), senao desempilha
	public var handlesBackAction = true
	//Cenas por chave, com fila de troca, pilha e pre-carga (Fase 4)
	public private(set) lazy var scenes = SGSceneManager(engine: self)
	public var currentLevel: SGLevel? { return scenes.current }

	//Interpola o desenho entre dois passos (desenha a cada quadro da tela,
	//mesmo sem passo novo); desligado, desenha so quando a logica andou
	public var interpolatesFrames = true

	//Resolucao de design e como ela cai na tela; a camera do mundo; o renderer
	//(o back buffer CoreGraphics por padrao, o gravador nos testes)
	public let viewport: SGViewport
	public let camera: SGCamera
	public var renderer: SGRenderer
	public var clearColor = SGColor.black

	//Servicos de plataforma injetados (Fase 7): assets, audio, persistencia,
	//haptica e relogio. O relogio so mede o trabalho do quadro; o dt vem do host
	public let services: SGEngineServices
	public let loop = SGGameLoop()
	public var clock: SGClock
	{
		get { return services.clock }
		set { services.clock = newValue }
	}

	//Os sensores do aparelho, congelados por quadro; nada ligado ate alguem pedir
	public private(set) lazy var sensors = SGSensorState(service: { [unowned self] in self.services.sensors })

	//Medidas do quadro e o governador de qualidade (histerese + estado
	//termico do aparelho); as cenas leem `quality`
	public let stats = SGFrameStats()
	public let governor = SGPerformanceGovernor()
	public var quality: SGQualitySettings { return governor.settings }

	//Salto maximo de tempo aceito num quadro (volta do segundo plano, breakpoint)
	public var maxFrameDelta: TimeInterval = 0.25

	public private(set) var isRunning = false
	public private(set) var isPaused = false
	private var sceneJustEntered = false

	//Overlay de estatisticas, ligado por SG_STATS=1 no ambiente (ou por
	//showStats em tempo de execucao)
	public var showStats = false
	private var stepsThisSecond = 0
	private var currentSteps = 0

	/***********************************************************
	*Name: SGEngine
	*Description: constructor. Offscreen skips the surface (headless render).
	*Parameters: Int, Int, Bool
	*Return: None
	************************************************************/
	public init(width: Int = 800, height: Int = 600, offscreen: Bool = false,
	            designSize: CGSize = CGSize(width: 1920, height: 1080), policy: SGViewportPolicy = .fit,
	            services: SGEngineServices = SGEngineServices())
	{
		self.services = services
		let window = SGWindowManager(width: width, height: height, offscreen: offscreen)
		windowManager = window
		viewport = SGViewport(designSize: designSize, screenSize: CGSize(width: width, height: height), policy: policy)
		camera = SGCamera(viewport: viewport)
		renderer = SGCoreGraphicsRenderer(window: window)
		SGTimeManager.fixedDeltaTime = loop.fixedDeltaTime

		showStats = ProcessInfo.processInfo.environment["SG_STATS"] == "1"

		//Uma mudanca de tier chega a cena corrente e as empilhadas
		governor.onChange = { [weak self] settings in self?.scenes.notifyQualityChanged(settings) }
	}

	//Tamanho do passo logico, em segundos (padrao 1/60). O jogo do aviao usa
	//1/30, porque suas cenas foram calibradas por quadro de 33 ms.
	public var fixedDeltaTime: TimeInterval
	{
		get { return loop.fixedDeltaTime }
		set
		{
			loop.fixedDeltaTime = newValue
			SGTimeManager.fixedDeltaTime = loop.fixedDeltaTime
		}
	}

	/***********************************************************
	*Name: addLevel
	*Description: add a new level to the engine levels list
	*Parameters: SGLevel
	*Return: none
	************************************************************/
	public func addLevel(_ newLevel: SGLevel)
	{
		//Chave pela ordem de registro: "level0", "level1"...; o jogo registra
		//as suas por nome em engine.scenes
		scenes.registerInstance(SGSceneKey("level\(scenes.keys.count)"), newLevel)
	}

	/***********************************************************
	*Name: setCurrentLevel
	*Description: define the current level to be executed, by index in the
	*             registration order
	*Parameters: Int
	*Return: none
	************************************************************/
	public func setCurrentLevel(_ levelIndex: Int)
	{
		//Compatibilidade: pede a troca pela chave da posicao; e aplicada no
		//inicio do proximo quadro (ou agora, se o motor ainda nao anda)
		guard let key = scenes.key(at: levelIndex) else { return }
		scenes.switchTo(key)
		if !isRunning
		{
			scenes.applyPending()
		}
	}

	/***********************************************************
	*Name: start
	*Description: mounts the first scene and marks the engine running. The
	*             host then drives it with tick(dt) once per display frame
	*             (SGDisplayLinkDriver on iOS). Nothing is spawned here.
	*Parameters: Int
	*Return: none
	************************************************************/
	public func start(at index: Int = 0)
	{
		if currentLevel == nil, !scenes.hasPending, let key = scenes.key(at: index)
		{
			start(with: key)
			return
		}

		isRunning = true
	}

	public func start(with key: SGSceneKey)
	{
		scenes.switchTo(key)
		scenes.applyPending()
		isRunning = true
	}

	/***********************************************************
	*Name: tick
	*Description: one display frame. Turns the elapsed real time into fixed
	*             logic steps and draws once if any step ran. Input edges are
	*             promoted on the first step only, so a tap is seen exactly
	*             once whatever the display rate; a frame with zero steps
	*             keeps them for the next frame that steps.
	*Parameters: TimeInterval (seconds since the previous tick)
	*Return: Int (logic steps run)
	************************************************************/
	@discardableResult
	public func tick(_ frameDelta: TimeInterval) -> Int
	{
		guard isRunning, !isPaused else
		{
			return 0
		}

		let workStart = clock.now()

		//O quadro em que uma cena entra e longo: ela monta seus objetos e tudo
		//e desenhado pela primeira vez. Recuperar esse tempo adiantaria as
		//animacoes varios passos antes de algo ter sido visto, entao o primeiro
		//intervalo de uma cena vale no maximo um passo.
		let longest = sceneJustEntered ? loop.fixedDeltaTime : maxFrameDelta
		sceneJustEntered = false
		let delta = min(longest, max(0, frameDelta))

		//A SUPERFICIE MANDA O TAMANHO DELA (no iOS, a tela inteira). A TROCA DO
		//BACK BUFFER ACONTECE AQUI, ENTRE DOIS QUADROS, NUNCA NO MEIO DE UM; O
		//VIEWPORT RECALCULA A ESCALA DO DESIGN PARA A TELA NOVA
		if let window = windowManager, window.applyPendingResolution()
		{
			viewport.resize(CGSize(width: window.width, height: window.height))
		}
		SGTimeManager.beginFrame()

		//A troca pedida no quadro anterior (e ja pre-carregada) acontece aqui,
		//entre dois quadros: a cena nova nasce no inicio de um passo
		sceneJustEntered = scenes.applyPending()

		//As fontes (controle, inclinacao) escrevem o estado deste quadro; o
		//dedo principal vira o ponteiro do snapshot
		for source in inputSources
		{
			source.poll(into: input)
		}
		syncPointer()
		sensors.beginFrame()

		var firstStep = true
		let steps = loop.advance(delta)
		{
			let keepGoing = self.step(firstOfFrame: firstStep)
			firstStep = false
			return keepGoing
		}

		//Interpolando, todo quadro da tela desenha (a fracao de passo acumulada
		//move os nos entre dois passos); senao, so quando a logica andou
		if currentLevel != nil && (steps > 0 || (interpolatesFrames && loop.accumulator > 0))
		{
			render()
		}

		recordFrame(workMs: (clock.now() - workStart) * 1000.0, steps: steps)
		return steps
	}

	/***********************************************************
	*Name: step
	*Description: one fixed logic step: scheduler, scene logic, sprites.
	*Parameters: Bool (first step of this frame: input edges are promoted)
	*Return: Bool (false when the scene switched: stop this frame's steps)
	************************************************************/
	private func step(firstOfFrame: Bool) -> Bool
	{
		guard let level = currentLevel else
		{
			return false
		}

		SGTimeManager.beginStep(loop.fixedDeltaTime)
		camera.recordStep()

		if firstOfFrame
		{
			touchScreen.beginFrame()
			input.beginFrame()
		}
		else
		{
			touchScreen.beginStep()
			input.beginStep()
		}

		//Acao global "voltar" (botao B, ESC, remoto): a cena consome ou desempilha
		if handlesBackAction && inputMap.justPressed(.back, input.snapshot)
		{
			scenes.handleBack()
		}

		services.audio.update(SGTimeManager.getDeltaTime())
		scenes.update(SGTimeManager.getDeltaTime())
		level.step(SGTimeManager.getDeltaTime())

		//A cena pediu uma troca: os passos restantes do quadro sao dela ainda
		//(a troca e aplicada no inicio do proximo quadro), mas um pedido sem
		//pre-carga nao precisa esperar mais um quadro de logica
		return true
	}

	/***********************************************************
	*Name: render
	*Description: one frame: the world under the camera, then the HUD in
	*             design space, then the stats. end() presents the frame.
	*Parameters: none
	*Return: none
	************************************************************/
	//O primeiro dedo da SGTouchScreen como ponteiro do snapshot
	private func syncPointer()
	{
		let p = touchScreen.getPosition()
		if touchScreen.isTouching()
		{
			input.onPointerDown(p)
		}
		else
		{
			input.onPointerUp(p)
		}
	}

	private func render()
	{
		guard let level = currentLevel else { return }

		renderer.interpolation = interpolatesFrames ? loop.alpha : 1
		renderer.begin(viewport: viewport, clearColor: clearColor)
		renderer.pushCamera(camera)
		level.render(renderer)
		renderer.pop()
		level.renderHud(renderer)

		if scenes.isLoading
		{
			renderLoadingBar(renderer)
		}

		//A cobertura da transicao, por cima de tudo (menos das estatisticas)
		if scenes.overlayAlpha > 0
		{
			renderer.drawRect(viewport.visibleRect, .fill(scenes.overlayColor.withAlpha(scenes.overlayAlpha)))
		}

		if showStats
		{
			renderStats(renderer)
		}

		renderer.end()
	}

	//A barra de carregamento da proxima cena, na base da zona segura
	private func renderLoadingBar(_ renderer: SGRenderer)
	{
		let safe = viewport.safeRect
		let width = Double(safe.width) * 0.6
		let x = Double(safe.midX) - width / 2
		let y = Double(safe.maxY) - 40
		renderer.drawRect(CGRect(x: x, y: y, width: width, height: 16), .fill(SGColor(red: 0, green: 0, blue: 0, alpha: 0.6)))
		renderer.drawRect(CGRect(x: x + 2, y: y + 2, width: (width - 4) * scenes.loadProgress, height: 12), .fill(.white))
	}

	/***********************************************************
	*Name: stepOnce
	*Description: advances exactly one fixed step and draws, synchronously.
	*             For the headless tests and tools.
	*Parameters: none
	*Return: none
	************************************************************/
	public func stepOnce()
	{
		if !isRunning
		{
			start()
		}

		loop.reset()
		tick(loop.fixedDeltaTime)
	}

	/***********************************************************
	*Name: pause / resume
	*Description: the host stops ticking while the app is in the background;
	*             pause also silences the audio and resume brings it back and
	*             drops touches made meanwhile. Idempotent.
	*Parameters: none
	*Return: none
	************************************************************/
	public func pause()
	{
		guard !isPaused else { return }
		isPaused = true
		services.audio.pauseAll()
		sensors.suspend()
		scenes.pauseCurrent()
	}

	public func resume()
	{
		guard isPaused else { return }
		isPaused = false
		services.audio.resumeAll()
		sensors.resume()
		loop.reset()
		touchScreen.reset()
		input.reset()
		scenes.resumeCurrent()
	}

	public func finish()
	{
		isRunning = false
		sensors.disableAll()
	}

	/***********************************************************
	*Name: quit
	*Description: o botao SAIR do menu. No desktop para o laco e o processo
	*             termina junto. No iOS um app nao se encerra sozinho (exit()
	*             e motivo de rejeicao na App Review e nao da chance de salvar
	*             nada), entao voltar para a primeira cena registrada e o mais
	*             perto de "fechar" que o jogo pode fazer.
	*Parameters: none
	*Return: none
	************************************************************/
	public func quit()
	{
		#if os(iOS)
		if let first = scenes.key(at: 0)
		{
			scenes.switchTo(first)
		}
		#else
		finish()
		#endif
	}

	// ---- medidor de quadro -------------------------------------------------

	private func recordFrame(workMs: Double, steps: Int)
	{
		stepsThisSecond += steps

		//Uma janela de um segundo fechou: o governador decide o tier (nao
		//observa enquanto uma cena carrega, como no Dart)
		if stats.record(workMs: workMs, now: clock.now())
		{
			currentSteps = stepsThisSecond
			stepsThisSecond = 0
			if !scenes.isLoading
			{
				governor.observe(stats)
			}
		}
	}

	/***********************************************************
	*Name: renderStats
	*Description: draws the frame-time meter over the finished frame. Green
	*             while the worst frame of the last second stayed inside one
	*             fixed step, red once it spilled past it.
	*Parameters: none
	*Return: none
	************************************************************/
	private func renderStats(_ renderer: SGRenderer)
	{
		let budgetMs = loop.fixedDeltaTime * 1000.0
		let line = String(format: "FPS %d  passos %d  %.1f ms  pico %.1f / %.1f ms  %@",
		                  stats.fps, currentSteps, stats.lastMs, stats.peakMs, budgetMs,
		                  String(describing: governor.profile))

		let safe = viewport.safeRect
		let color = stats.peakMs > budgetMs
			? SGColor(red: 1, green: 0.2, blue: 0.2)
			: SGColor(red: 0.3, green: 1, blue: 0.4)

		renderer.drawRect(CGRect(x: safe.minX, y: safe.minY, width: 720, height: 40),
		                  .fill(SGColor(red: 0, green: 0, blue: 0, alpha: 0.63)))
		renderer.drawText(line, at: SGVector2D(Double(safe.minX) + 12, Double(safe.minY) + 6),
		                  style: SGTextStyle(fontSize: 26, color: color, bold: true))
	}
}

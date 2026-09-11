/***********************************************************************
*Name: SGEngine
*Description: class that controls all resources of the engine
*Author: Silvano Malfatti
*Date: 01/05/20
************************************************************************/

import CoreGraphics
import Foundation

// Motor. Igual ao JGEngine: roda o laco do jogo na sua propria thread, a
// FRAME_TIME de 33 ms (~30 FPS), descontando o tempo de processamento do
// quadro do tempo de sono. Cada update() chama, nesta ordem, execute() (logica
// da cena), update() (sprites), clearBackBuffer() e render().
public final class SGEngine
{
	//Constants of the class
	private let FRAME_TIME: Double = 33

	//Class attributes
	public var windowManager: SGWindowManager?
	//Entrada iOS-nativa: tela de toque/gestos e sensores de movimento
	public let touchScreen = SGTouchScreen()
	public let accelerometer = SGAccelerometer()
	public let gyroscope = SGGyroscope()
	public var currentLevel: SGLevel?
	private var vetLevels: [SGLevel] = []
	private var executing = true
	private var thread: Thread?
	//Indice da cena inicial, montada pela PROPRIA thread do laco em run(): toda
	//construcao de cena (imagens, sons, caches estaticos) fica numa unica thread
	private var startIndex = 0

	//Pausa pedida pelo host (thread principal: app em segundo plano) e honrada
	//pela thread do laco entre dois quadros
	private let pauseLock = NSCondition()
	private var pauseRequested = false
	public private(set) var isPaused = false

	//Medidor de tempo de quadro, ligado por SG_STATS=1 no ambiente (ou por
	//showStats em tempo de execucao). Mede o trabalho por quadro para conferir
	//uma maquina fraca contra o orcamento de 33 ms.
	public var showStats = false
	private var lastWorkNanos: UInt64 = 0
	private var maxWorkNanos: UInt64 = 0
	private var peakWorkNanos: UInt64 = 0
	private var framesThisSecond = 0
	private var currentFps = 0
	private var statsWindowStart: UInt64 = 0

	/***********************************************************
	*Name: SGEngine
	*Description: constructor. Offscreen skips the window (headless render).
	*Parameters: Int, Int, Bool
	*Return: None
	************************************************************/
	public init(width: Int = 800, height: Int = 600, offscreen: Bool = false)
	{
		windowManager = SGWindowManager(width: width, height: height, offscreen: offscreen)

		showStats = ProcessInfo.processInfo.environment["SG_STATS"] == "1"
	}

	/***********************************************************
	*Name: addLevel
	*Description: add a new level to the engine levels list
	*Parameters: SGLevel
	*Return: none
	************************************************************/
	public func addLevel(_ newLevel: SGLevel)
	{
		newLevel.setGameManager(self)
		vetLevels.append(newLevel)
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
		guard levelIndex >= 0 && levelIndex < vetLevels.count else
		{
			return
		}

		currentLevel?.free()
		currentLevel = vetLevels[levelIndex]
		currentLevel?.initScene()

		SGTimeManager.restart()
		touchScreen.reset()
	}

	/***********************************************************
	*Name: start
	*Description: starts the engine execution (windowed), at a given level index
	*Parameters: Int
	*Return: none
	************************************************************/
	public func start(at index: Int = 0)
	{
		//A cena inicial e montada em run(), ja na thread do laco, para que os
		//caches estaticos (imagens, sons, relogio, fontes) nunca sejam tocados
		//pela thread principal e pela do laco ao mesmo tempo
		startIndex = index

		//A superficie (NSView/UIView) e criada e ligada pelo app antes do start;
		//o motor so monta a cena e sobe o laco

		let loopThread = Thread { [weak self] in self?.run() }
		loopThread.name = "SGEngine.loop"
		loopThread.stackSize = 1 << 20
		thread = loopThread
		loopThread.start()
	}

	/***********************************************************
	*Name: run
	*Description: the game loop, on its own thread
	*Parameters: none
	*Return: none
	************************************************************/
	private func run()
	{
		if !vetLevels.isEmpty
		{
			setCurrentLevel(startIndex)
		}

		SGTimeManager.restart()
		statsWindowStart = DispatchTime.now().uptimeNanoseconds

		while executing
		{
			waitWhilePaused()

			if !executing
			{
				break
			}

			let frameStart = DispatchTime.now().uptimeNanoseconds

			//So publica um quadro que foi de fato desenhado: quando a cena acabou
			//de trocar (ou nao ha cena) o back buffer nao foi limpo nem desenhado,
			//e apresentar faria um restoreGState sem o saveGState correspondente
			if update()
			{
				windowManager?.presentFrame()
			}

			recordFrame(DispatchTime.now().uptimeNanoseconds &- frameStart)
			sleepRemainder(frameStart)
		}
	}

	/***********************************************************
	*Name: pause / resume
	*Description: the host asks the loop to stop between two frames (the app
	*             went to the background) and to go on later. Audio is paused
	*             and resumed by the loop thread itself, so the sound managers
	*             are still touched by a single thread. Pending touch edges are
	*             dropped on resume so a tap made while paused does not fire.
	*Parameters: none
	*Return: none
	************************************************************/
	public func pause()
	{
		pauseLock.lock()
		pauseRequested = true
		pauseLock.unlock()
	}

	public func resume()
	{
		pauseLock.lock()
		pauseRequested = false
		pauseLock.broadcast()
		pauseLock.unlock()
	}

	private func waitWhilePaused()
	{
		pauseLock.lock()

		guard pauseRequested else
		{
			pauseLock.unlock()
			return
		}

		isPaused = true
		SGSoundManager.pauseAll()

		while pauseRequested && executing
		{
			pauseLock.wait()
		}

		isPaused = false
		pauseLock.unlock()

		SGSoundManager.resumeAll()
		//O tempo parado nao vira um salto nos temporizadores nem um toque antigo
		SGTimeManager.restart()
		touchScreen.reset()
	}

	/***********************************************************
	*Name: update
	*Description: one frame of scene logic and drawing
	*Parameters: none
	*Return: none
	************************************************************/
	@discardableResult
	private func update() -> Bool
	{
		//A SUPERFICIE MANDA O TAMANHO DELA (no iOS, a tela inteira). A TROCA DO
		//BACK BUFFER ACONTECE AQUI, ENTRE DOIS QUADROS, NUNCA NO MEIO DE UM
		windowManager?.applyPendingResolution()

		SGTimeManager.update()
		touchScreen.beginFrame()

		guard let level = currentLevel else
		{
			return false
		}

		level.execute()

		//A logica da cena pode ter trocado o nivel corrente. Nesse caso o novo
		//so sera desenhado no proximo quadro.
		if level !== currentLevel
		{
			return false
		}

		level.update()

		windowManager?.clearBackBuffer()
		level.render()

		if showStats
		{
			renderStats()
		}

		return true
	}

	/***********************************************************
	*Name: recordFrame
	*Description: feeds the frame-time meter: the last frame's work time and,
	*             over a rolling one second window, the achieved frame count and
	*             the worst frame, so a spike over the 33 ms budget is visible.
	*Parameters: UInt64 (work time of the frame, nanoseconds)
	*Return: none
	************************************************************/
	private func recordFrame(_ workNanos: UInt64)
	{
		lastWorkNanos = workNanos

		if workNanos > maxWorkNanos
		{
			maxWorkNanos = workNanos
		}

		framesThisSecond += 1

		let now = DispatchTime.now().uptimeNanoseconds

		if now &- statsWindowStart >= 1_000_000_000
		{
			currentFps = framesThisSecond
			peakWorkNanos = maxWorkNanos
			framesThisSecond = 0
			maxWorkNanos = 0
			statsWindowStart = now
		}
	}

	/***********************************************************
	*Name: renderStats
	*Description: draws the frame-time meter over the finished frame. Green while
	*             the worst frame of the last second stayed inside the budget,
	*             red once it spilled past it.
	*Parameters: none
	*Return: none
	************************************************************/
	private func renderStats()
	{
		guard let window = windowManager else { return }

		let workMs = Double(lastWorkNanos) / 1_000_000.0
		let peakMs = Double(peakWorkNanos) / 1_000_000.0
		let line = String(format: "FPS %d   %.1f ms   pico %.1f / %.0f ms", currentFps, workMs, peakMs, FRAME_TIME)

		let g = window.context
		g.saveGState()
		g.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.63))
		g.fill(CGRect(x: 4, y: 4, width: 250, height: 22))
		g.restoreGState()

		let color = peakMs > FRAME_TIME
			? CGColor(red: 1, green: 0.2, blue: 0.2, alpha: 1)
			: CGColor(red: 0.3, green: 1, blue: 0.4, alpha: 1)
		window.drawString(line, 10, 20, size: 14, color: color)
	}

	/***********************************************************
	*Name: stepOnce
	*Description: run a single frame synchronously, for the headless render.
	*             Does update + present with no sleep and no thread.
	*Parameters: none
	*Return: none
	************************************************************/
	public func stepOnce()
	{
		if currentLevel == nil && !vetLevels.isEmpty
		{
			setCurrentLevel(startIndex)
		}

		if update()
		{
			windowManager?.presentFrame()
		}
	}

	/***********************************************************
	*Name: sleepRemainder
	*Description: sleep the remainder of the frame budget
	*Parameters: UInt64 (frame start, nanoseconds)
	*Return: none
	************************************************************/
	private func sleepRemainder(_ frameStart: UInt64)
	{
		let elapsedMs = Double(DispatchTime.now().uptimeNanoseconds &- frameStart) / 1_000_000.0
		let remaining = FRAME_TIME - elapsedMs

		if remaining <= 0
		{
			return
		}

		Thread.sleep(forTimeInterval: remaining / 1000.0)
	}

	public func finish()
	{
		executing = false

		//Acorda o laco se ele estiver parado numa pausa, para que termine
		pauseLock.lock()
		pauseLock.broadcast()
		pauseLock.unlock()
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
		if !vetLevels.isEmpty
		{
			setCurrentLevel(0)
		}
		#else
		finish()
		#endif
	}
}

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
		if !vetLevels.isEmpty
		{
			setCurrentLevel(index)
		}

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
		SGTimeManager.restart()
		statsWindowStart = DispatchTime.now().uptimeNanoseconds

		while executing
		{
			let frameStart = DispatchTime.now().uptimeNanoseconds

			update()
			windowManager?.presentFrame()
			recordFrame(DispatchTime.now().uptimeNanoseconds &- frameStart)
			pause(frameStart)
		}
	}

	/***********************************************************
	*Name: update
	*Description: one frame of scene logic and drawing
	*Parameters: none
	*Return: none
	************************************************************/
	private func update()
	{
		//A SUPERFICIE MANDA O TAMANHO DELA (no iOS, a tela inteira). A TROCA DO
		//BACK BUFFER ACONTECE AQUI, ENTRE DOIS QUADROS, NUNCA NO MEIO DE UM
		windowManager?.applyPendingResolution()

		SGTimeManager.update()
		touchScreen.beginFrame()

		guard let level = currentLevel else
		{
			return
		}

		level.execute()

		//A logica da cena pode ter trocado o nivel corrente. Nesse caso o novo
		//so sera desenhado no proximo quadro.
		if level !== currentLevel
		{
			return
		}

		level.update()

		windowManager?.clearBackBuffer()
		level.render()

		if showStats
		{
			renderStats()
		}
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
		update()
		windowManager?.presentFrame()
	}

	/***********************************************************
	*Name: pause
	*Description: sleep the remainder of the frame budget
	*Parameters: UInt64 (frame start, nanoseconds)
	*Return: none
	************************************************************/
	private func pause(_ frameStart: UInt64)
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
	}

	/***********************************************************
	*Name: quit
	*Description: encerra o jogo pelo botao SAIR. No desktop basta parar o laco
	*             (o processo termina junto); no iOS o app continua vivo com o
	*             ultimo quadro congelado, entao o processo e encerrado de fato.
	*             O iOS nao oferece um "fechar aplicativo" publico e a Apple
	*             desencoraja botoes de sair, mas e o comportamento pedido pelo
	*             menu. O pequeno atraso deixa o som do clique terminar.
	*Parameters: none
	*Return: none
	************************************************************/
	public func quit()
	{
		finish()

		#if os(iOS)
		accelerometer.stop()
		gyroscope.stop()

		DispatchQueue.main.asyncAfter(deadline: .now() + 0.3)
		{
			exit(0)
		}
		#endif
	}
}

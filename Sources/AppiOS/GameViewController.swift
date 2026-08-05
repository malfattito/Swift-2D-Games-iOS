//O view controller que hospeda o jogo: cria o motor, liga a superficie de
//render e a entrada de toque (SGTouchScreen), inicia os sensores de movimento e
//sobe o laco. O jogo e 800x600 (paisagem 4:3); a orientacao e travada em
//paisagem. Nao ha controles na tela: o menu e por toque e o jogo por inclinacao.

import UIKit
import SGames2D

final class GameViewController: UIViewController
{
	private let gameWidth = 800
	private let gameHeight = 600

	private var engine: SGEngine?
	private var surface: SGSurfaceView?

	override func viewDidLoad()
	{
		super.viewDidLoad()
		view.backgroundColor = .black

		//MOTOR + CENAS
		let engine = SGEngine(width: gameWidth, height: gameHeight, offscreen: false)
		registerScenes(engine)

		//SUPERFICIE DE RENDER + ENTRADA DE TOQUE (mesma view reconhece os gestos)
		let surface = SGSurfaceView(frame: view.bounds, gameWidth: gameWidth, gameHeight: gameHeight)
		surface.autoresizingMask = [.flexibleWidth, .flexibleHeight]
		surface.touchScreen = engine.touchScreen
		engine.windowManager?.surface = surface
		view.addSubview(surface)

		//SENSORES DE MOVIMENTO (o jogo usa o acelerometro para inclinar o aviao)
		engine.accelerometer.start()
		engine.gyroscope.start()

		self.engine = engine
		self.surface = surface

		engine.start(at: 0)
	}

	deinit
	{
		engine?.accelerometer.stop()
		engine?.gyroscope.stop()
		engine?.finish()
	}

	// ---- orientacao: paisagem (o back buffer e 4:3 deitado) -----------------

	override var supportedInterfaceOrientations: UIInterfaceOrientationMask
	{
		return .landscape
	}

	override var prefersStatusBarHidden: Bool { return true }
	override var prefersHomeIndicatorAutoHidden: Bool { return true }
}

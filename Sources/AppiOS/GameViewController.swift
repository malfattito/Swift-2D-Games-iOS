//O view controller que hospeda o jogo: cria o motor, liga a superficie de
//render e o input de toque, adiciona os controles na tela e sobe o laco.
//O jogo e 800x600 (paisagem 4:3); a orientacao e travada em paisagem.

import UIKit
import SGames2D

final class GameViewController: UIViewController
{
	private let gameWidth = 800
	private let gameHeight = 600

	private var engine: SGEngine?
	private var surface: SGSurfaceView?
	private var controls: GameControlsView?

	override func viewDidLoad()
	{
		super.viewDidLoad()
		view.backgroundColor = .black

		//MOTOR + CENAS
		let engine = SGEngine(width: gameWidth, height: gameHeight, offscreen: false)
		registerScenes(engine)

		//SUPERFICIE DE RENDER: recebe o quadro pronto e encaminha o toque como mouse
		let surface = SGSurfaceView(frame: view.bounds, gameWidth: gameWidth, gameHeight: gameHeight)
		surface.autoresizingMask = [.flexibleWidth, .flexibleHeight]
		surface.inputManager = engine.inputManager
		engine.windowManager?.surface = surface
		view.addSubview(surface)

		//CONTROLES NA TELA (D-pad + tiro + voltar), alimentando o mesmo InputManager
		let controls = GameControlsView(inputManager: engine.inputManager)
		controls.frame = view.bounds
		controls.autoresizingMask = [.flexibleWidth, .flexibleHeight]
		view.addSubview(controls)

		self.engine = engine
		self.surface = surface
		self.controls = controls

		engine.start(at: 0)
	}

	// ---- orientacao: paisagem (o back buffer e 4:3 deitado) -----------------

	override var supportedInterfaceOrientations: UIInterfaceOrientationMask
	{
		return .landscape
	}

	override var prefersStatusBarHidden: Bool { return true }
	override var prefersHomeIndicatorAutoHidden: Bool { return true }
}

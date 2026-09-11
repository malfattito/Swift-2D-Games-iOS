//O view controller que hospeda o jogo no iOS e no tvOS: cria a superficie e,
//no primeiro layout com area valida (quando os bounds ja sao os definitivos),
//o SGGameHost, que liga motor, viewport, renderer (Metal quando ha GPU),
//display link, sensores, controles, haptica, sessao de audio e o ciclo de
//vida do app. As cenas sao registradas por registerScenes.

import SGames2D
import SGames2DHost
import UIKit

final class GameViewController: UIViewController
{
	private var host: SGGameHost?
	private var surface: SGSurfaceView?

	override func viewDidLoad()
	{
		super.viewDidLoad()
		view.backgroundColor = .black

		//SUPERFICIE DE RENDER + ENTRADA DE TOQUE (mesma view reconhece os gestos)
		let surface = SGSurfaceView(frame: view.bounds)
		surface.autoresizingMask = [.flexibleWidth, .flexibleHeight]
		view.addSubview(surface)
		self.surface = surface
	}

	override func viewDidLayoutSubviews()
	{
		super.viewDidLayoutSubviews()
		iniciaMotorSeNecessario()
	}

	//O motor sobe no primeiro layout com area valida: e ali que se sabe o
	//tamanho real da tela, que vira o back buffer e a escala do viewport
	private func iniciaMotorSeNecessario()
	{
		guard host == nil, let surface = surface else { return }

		let tela = surface.backBufferSize
		guard tela.width > 1, tela.height > 1 else { return }

		let host = SGGameHost(surface: surface) { engine in registerScenes(engine) }
		self.host = host
		host.start(at: 0)
	}

	#if os(iOS)
	// ---- orientacao: paisagem (a tela inteira, seja qual for o aparelho) -----

	override var supportedInterfaceOrientations: UIInterfaceOrientationMask
	{
		return .landscape
	}

	override var prefersStatusBarHidden: Bool { return true }
	override var prefersHomeIndicatorAutoHidden: Bool { return true }
	#endif
}

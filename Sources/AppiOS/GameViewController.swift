//O view controller que hospeda o jogo: cria o motor, liga a superficie de
//render e a entrada de toque (SGTouchScreen), inicia os sensores de movimento e
//sobe o laco. NAO HA RESOLUCAO DE JOGO: o back buffer nasce do tamanho da tela
//(a view em tela cheia) e acompanha qualquer mudanca de layout, entao o quadro
//ocupa a tela inteira sem barras nem corte. Por isso o motor so e criado no
//primeiro layout, quando os bounds ja sao os definitivos (paisagem). A
//orientacao e travada em paisagem. Nao ha controles na tela: o menu e por toque
//e o jogo por inclinacao.

import UIKit
import SGames2D

final class GameViewController: UIViewController
{
	private var engine: SGEngine?
	private var surface: SGSurfaceView?
	private var lifecycleObservers: [NSObjectProtocol] = []

	override func viewDidLoad()
	{
		super.viewDidLoad()
		view.backgroundColor = .black

		//SESSAO DE AUDIO: respeita o interruptor de silencio e trata ligacoes
		SGAudioSession.configure()

		//CICLO DE VIDA DO APP: em segundo plano o laco para (o iOS encerra apps
		//que seguem desenhando suspensos), os sensores param e a musica pausa;
		//ao voltar, tudo retoma. O motor faz a pausa entre dois quadros.
		let center = NotificationCenter.default
		lifecycleObservers = [
			center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main)
			{
				[weak self] _ in self?.pausaJogo()
			},
			center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main)
			{
				[weak self] _ in self?.retomaJogo()
			}
		]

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
	//tamanho real da tela, que vira a resolucao do back buffer
	private func iniciaMotorSeNecessario()
	{
		guard engine == nil, let surface = surface else { return }

		let tela = surface.backBufferSize
		guard tela.width > 1, tela.height > 1 else { return }

		//MOTOR NO TAMANHO DA TELA + CENAS
		let engine = SGEngine(width: tela.width, height: tela.height, offscreen: false)
		registerScenes(engine)

		//A SUPERFICIE MANDA O TAMANHO DELA; O MOTOR REFAZ O BACK BUFFER
		surface.touchScreen = engine.touchScreen
		surface.onResize = { [weak engine] largura, altura in
			engine?.windowManager?.requestResolution(largura, altura)
		}
		engine.windowManager?.surface = surface

		//SENSORES DE MOVIMENTO (o jogo usa o acelerometro para inclinar o aviao)
		engine.accelerometer.start()
		engine.gyroscope.start()

		self.engine = engine

		engine.start(at: 0)
	}

	private func pausaJogo()
	{
		guard let engine = engine else { return }
		engine.pause()
		engine.accelerometer.stop()
		engine.gyroscope.stop()
	}

	private func retomaJogo()
	{
		guard let engine = engine else { return }
		engine.accelerometer.start()
		engine.gyroscope.start()
		engine.resume()
	}

	deinit
	{
		for observer in lifecycleObservers
		{
			NotificationCenter.default.removeObserver(observer)
		}
		engine?.accelerometer.stop()
		engine?.gyroscope.stop()
		engine?.finish()
	}

	// ---- orientacao: paisagem (a tela inteira, seja qual for o aparelho) -----

	override var supportedInterfaceOrientations: UIInterfaceOrientationMask
	{
		return .landscape
	}

	override var prefersStatusBarHidden: Bool { return true }
	override var prefersHomeIndicatorAutoHidden: Bool { return true }
}

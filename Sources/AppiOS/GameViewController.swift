//O view controller que hospeda o jogo: cria o motor, liga a superficie de
//render e a entrada de toque (SGTouchScreen), inicia os sensores de movimento e
//liga o CADisplayLink que chama engine.tick() a cada quadro da tela (tudo na
//thread principal). NAO HA RESOLUCAO DE JOGO: o back buffer nasce do tamanho da tela
//(a view em tela cheia) e acompanha qualquer mudanca de layout, entao o quadro
//ocupa a tela inteira sem barras nem corte. Por isso o motor so e criado no
//primeiro layout, quando os bounds ja sao os definitivos (paisagem). A
//orientacao e travada em paisagem. Nao ha controles na tela: o menu e por toque
//e o jogo por inclinacao.

import Metal
import SGames2D
import SGames2DHost
import UIKit

final class GameViewController: UIViewController
{
	private var engine: SGEngine?
	private var surface: SGSurfaceView?
	private var motion: SGMotionDriver?
	private var display: SGDisplayLinkDriver?
	private var gamepad: SGGameControllerDriver?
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

		//A SUPERFICIE MANDA O TAMANHO DELA; O MOTOR REFAZ O BACK BUFFER E O
		//VIEWPORT RECALCULA A ESCALA DO DESIGN (1920x1080) PARA A TELA. OS
		//TOQUES CHEGAM AO MOTOR JA EM UNIDADES DE DESIGN; A AREA SEGURA
		//(NOTCH, INDICADOR) VIRA O safeRect DO HUD
		surface.touchScreen = engine.touchScreen
		surface.viewport = engine.viewport
		surface.onResize = { [weak engine] largura, altura in
			engine?.windowManager?.requestResolution(largura, altura)
		}
		surface.onSafeAreaChange = { [weak engine] insets in
			engine?.viewport.safeInsets = insets
		}
		engine.windowManager?.surface = surface

		//BACKEND DE RENDER: METAL QUANDO HA GPU (SG_RENDERER=cg forca o back
		//buffer CoreGraphics). O contrato e o mesmo; os goldens tambem.
		let forceCoreGraphics = ProcessInfo.processInfo.environment["SG_RENDERER"] == "cg"
		if !forceCoreGraphics, let device = MTLCreateSystemDefaultDevice(),
		   let metal = SGMetalRenderer(device: device), let layer = surface.enableMetal(device: device)
		{
			metal.layer = layer
			engine.renderer = metal
			SGLog.info("GameViewController: renderer Metal (\(device.name))")
		}
		else
		{
			SGLog.info("GameViewController: renderer CoreGraphics")
		}

		//SENSORES DE MOVIMENTO (o jogo usa o acelerometro para inclinar o aviao):
		//o driver do host le o CoreMotion e escreve nos sensores do motor
		let motion = SGMotionDriver(engine: engine)
		motion.start()
		self.motion = motion

		//ENTRADA POR ACOES: inclinacao como stick (tiltX/tiltY), controles
		//fisicos (MFi/PlayStation/Xbox) e haptica. As cenas so leem acoes.
		engine.inputMap.bindTilt()
		engine.inputSources.append(SGTilt(accelerometer: engine.accelerometer))
		let gamepad = SGGameControllerDriver()
		engine.inputSources.append(gamepad)
		self.gamepad = gamepad
		engine.services.haptics = SGUIKitHaptics()

		self.engine = engine

		//MONTA A PRIMEIRA CENA E LIGA O DISPLAY LINK: dali em diante o motor so
		//anda quando a tela pede um quadro
		engine.start(at: 0)
		let display = SGDisplayLinkDriver(engine: engine)
		display.start()
		self.display = display
	}

	//AVISO DE MEMORIA: DESCARTA AS TEXTURAS QUE NENHUMA CENA SEGURA
	override func didReceiveMemoryWarning()
	{
		super.didReceiveMemoryWarning()
		engine?.services.assets.purgeUnreferenced()
	}

	private func pausaJogo()
	{
		display?.stop()
		engine?.pause()
		motion?.stop()
	}

	private func retomaJogo()
	{
		guard engine?.isPaused == true else { return }
		motion?.start()
		engine?.resume()
		display?.start()
	}

	deinit
	{
		for observer in lifecycleObservers
		{
			NotificationCenter.default.removeObserver(observer)
		}
		display?.stop()
		motion?.stop()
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

//Viewport, camera, pilha de transformacoes e o renderer gravador. O teste
//central reproduz o golden scene_camera_hud do MOTOR DART chamada por chamada:
//se a matematica de camera, cull e formatacao e a mesma, o arquivo bate byte
//a byte, e os dois motores passam a poder ser conferidos pelos mesmos goldens.

import CoreGraphics
import XCTest
@testable import Game
@testable import SGames2D
import SGames2DTesting

final class RenderTests: XCTestCase
{
	// ---- SGViewport ------------------------------------------------------------

	func testFitCentralizaComBarrasNoIphone()
	{
		let v = SGViewport(screenSize: CGSize(width: 844, height: 390), policy: .fit)
		let s = 390.0 / 1080.0
		XCTAssertEqual(v.scale, s, accuracy: 1e-12)
		XCTAssertEqual(v.offset.x, (844 - 1920 * s) / 2, accuracy: 1e-9, "barras laterais iguais")
		XCTAssertEqual(v.offset.y, 0, accuracy: 1e-9)
		XCTAssertEqual(v.visibleRect, v.designRect)

		let p = v.screenToDesign(v.designToScreen(SGVector2D(123, 456)))
		XCTAssertEqual(p.x, 123, accuracy: 1e-9)
		XCTAssertEqual(p.y, 456, accuracy: 1e-9)
	}

	func testExpandMostraMaisMundoSemBarras()
	{
		let v = SGViewport(screenSize: CGSize(width: 844, height: 390), policy: .expand)
		XCTAssertEqual(v.scaleX, v.scaleY)
		XCTAssertGreaterThan(v.visibleRect.width, 1920, "a area visivel cresce na largura")
		XCTAssertEqual(v.visibleRect.height, 1080, accuracy: 1e-9)
		XCTAssertLessThan(v.visibleRect.minX, 0)
	}

	func testIpadFitDeixaBarrasEmCimaEEmbaixo()
	{
		let v = SGViewport(screenSize: CGSize(width: 1024, height: 768), policy: .fit)
		XCTAssertEqual(v.offset.x, 0, accuracy: 1e-9)
		XCTAssertGreaterThan(v.offset.y, 0)
	}

	func testZonaSeguraUsaFracaoEInsetsDoAparelho()
	{
		let v = SGViewport(screenSize: CGSize(width: 1920, height: 1080), policy: .fit, safeAreaFraction: 0.05)
		XCTAssertEqual(v.safeRect.minX, 96, accuracy: 1e-9)
		XCTAssertEqual(v.safeRect.minY, 54, accuracy: 1e-9)

		//Notch de 59 pontos a esquerda numa tela 1:1 vence a fracao de 5%
		v.safeInsets = SGEdgeInsets(left: 200)
		XCTAssertEqual(v.safeRect.minX, 200, accuracy: 1e-9)
		XCTAssertEqual(v.safeRect.maxX, 1920 - 96, accuracy: 1e-9)
	}

	func testTelaVaziaNaoDivideporZero()
	{
		let v = SGViewport(screenSize: .zero)
		XCTAssertEqual(v.scale, 1)
		XCTAssertEqual(v.visibleRect, v.designRect)
	}

	// ---- SGCamera --------------------------------------------------------------

	func testCameraAZoom2MostraMundoDe960x540()
	{
		let v = SGViewport(screenSize: CGSize(width: 1920, height: 1080))
		let c = SGCamera(viewport: v)
		c.zoom = 2
		c.lookAt(SGVector2D(480, 270))
		XCTAssertEqual(c.visibleWorldRect, CGRect(x: 0, y: 0, width: 960, height: 540))

		let d = c.worldToDesign(SGVector2D(0, 0))
		XCTAssertEqual(d.x, 0, accuracy: 1e-9)
		XCTAssertEqual(d.y, 0, accuracy: 1e-9)
		let w = c.designToWorld(SGVector2D(1920, 1080))
		XCTAssertEqual(w.x, 960, accuracy: 1e-9)
		XCTAssertEqual(w.y, 540, accuracy: 1e-9)
	}

	func testCameraRespeitaOsLimitesDoMundo()
	{
		let v = SGViewport(screenSize: CGSize(width: 1920, height: 1080))
		let c = SGCamera(viewport: v)
		c.bounds = CGRect(x: 0, y: 0, width: 4000, height: 3000)
		c.lookAt(SGVector2D(-500, 10_000))
		XCTAssertEqual(c.position.x, 960, accuracy: 1e-9, "meia tela a partir da borda")
		XCTAssertEqual(c.position.y, 3000 - 540, accuracy: 1e-9)

		//Mundo menor que a tela: centraliza
		c.bounds = CGRect(x: 0, y: 0, width: 100, height: 100)
		c.lookAt(SGVector2D(0, 0))
		XCTAssertEqual(c.position.x, 50, accuracy: 1e-9)
	}

	func testCameraSalvaERestaura()
	{
		let v = SGViewport(screenSize: CGSize(width: 1920, height: 1080))
		let c = SGCamera(viewport: v)
		c.zoom = 3
		c.position = SGVector2D(1, 2)
		let saved = c.save()
		c.reset()
		XCTAssertEqual(c.zoom, 1)
		c.restore(saved)
		XCTAssertEqual(c.zoom, 3)
		XCTAssertEqual(c.position, SGVector2D(1, 2))
	}

	// ---- pilha e cull ------------------------------------------------------------

	func testCullAcompanhaATransformacaoLocal()
	{
		let r = SGRecordingRenderer()
		let v = SGViewport(screenSize: CGSize(width: 1920, height: 1080))
		r.begin(viewport: v, clearColor: .black)
		XCTAssertEqual(r.cullRect, CGRect(x: 0, y: 0, width: 1920, height: 1080))

		r.pushTransform(translation: SGVector2D(100, 50))
		XCTAssertEqual(r.cullRect, CGRect(x: -100, y: -50, width: 1920, height: 1080))

		r.pushTransform(scale: SGVector2D(2, 2))
		XCTAssertEqual(r.cullRect, CGRect(x: -50, y: -25, width: 960, height: 540))

		r.pushClipRect(CGRect(x: 0, y: 0, width: 100, height: 100))
		XCTAssertEqual(r.cullRect, CGRect(x: 0, y: 0, width: 100, height: 100))

		r.pop(); r.pop(); r.pop()
		XCTAssertEqual(r.depth, 0)
		r.end()
	}

	func testFormatoDeNumerosComoNoDart()
	{
		XCTAssertEqual(SGDrawListFormat.number(963.0629), "963.063")
		XCTAssertEqual(SGDrawListFormat.number(1.4700001), "1.47")
		XCTAssertEqual(SGDrawListFormat.number(-0.0001), "0")
		XCTAssertEqual(SGDrawListFormat.number(1920), "1920")
		XCTAssertEqual(SGDrawListFormat.number(-616.72), "-616.72")
		XCTAssertEqual(SGDrawListFormat.color(SGColor(argb: 0x80000000)), "#80000000")
		XCTAssertEqual(SGDrawListFormat.color(.white), "#FFFFFFFF")
	}

	// ---- o golden compartilhado com o Dart ----------------------------------------

	func testGoldenSceneCameraHudDoMotorDart()
	{
		let r = SGRecordingRenderer()
		let v = SGViewport(screenSize: CGSize(width: 1920, height: 1080))
		//A cena Dart segue um no a 60 px/s por tres passos e desenha com a fracao
		//de passo acumulada: a camera fica em 963,0625 (o golden imprime 963,063)
		let camera = SGCamera(viewport: v)
		camera.position = SGVector2D(963.0625, 540)
		camera.zoom = 1.5
		camera.rotation = 0.2

		let tiles = SGImageManager.placeholder(width: 64, height: 64, id: "tiles.png")
		let p = SGImageManager.placeholder(width: 64, height: 64, id: "p.png")

		r.begin(viewport: v, clearColor: .black)
		r.pushCamera(camera)

		//Uma camada de tiles 4x4 em (800, 400), com o inset de meio texel
		r.pushTransform(translation: SGVector2D(800, 400))
		for y in 0 ..< 4
		{
			for x in 0 ..< 4
			{
				r.drawImageRect(tiles, source: CGRect(x: 0.5, y: 0.5, width: 31, height: 31),
				                destination: CGRect(x: x * 32, y: y * 32, width: 32, height: 32))
			}
		}
		r.pop()

		//Um sprite com um retangulo por cima, num no em (964, 540)
		r.pushTransform(translation: SGVector2D(964, 540))
		r.drawImage(p, source: CGRect(x: 32, y: 32, width: 32, height: 32), position: .zero)
		r.drawRect(CGRect(x: -5, y: -45, width: 10, height: 10), .fill(SGColor(argb: 0xFFFF0000)))
		r.pop()

		r.drawText("score 12", at: SGVector2D(700, 300), style: .hud)
		r.pop()

		//O HUD, fora da camera
		r.drawRect(CGRect(x: 20, y: 20, width: 200, height: 30), .fill(SGColor(argb: 0x80000000)))
		r.drawText("HUD", at: SGVector2D(30, 24), style: .hud)
		r.end()

		expectDrawList(r, "dart_scene_camera_hud")
	}

	// ---- goldens das cenas do jogo ----------------------------------------------------

	private func recordScene(_ cena: Cena, steps: Int = 1) -> SGRecordingRenderer
	{
		let engine = SGEngine(width: 1920, height: 1080, offscreen: true)
		let recorder = SGRecordingRenderer()
		engine.renderer = recorder
		registerScenes(engine)
		engine.setCurrentLevel(cena.rawValue)
		awaitLoading(engine)
		for _ in 0 ..< steps { engine.stepOnce() }
		XCTAssertTrue(engine.scenes.currentKey == cena.key)
		return recorder
	}

	func testGoldenMenu()
	{
		expectDrawList(recordScene(.menu), "menu")
	}

	func testGoldenControles()
	{
		expectDrawList(recordScene(.controles), "controles")
	}

	func testGoldenTopDownDesenhaChaoPredioseCarro()
	{
		let r = recordScene(.topdown)
		//A camera enquadra 12 linhas de 96 px: uns 21x12 tiles de chao, mais os telhados
		XCTAssertGreaterThan(r.ofKind(.imageRect).count, 21 * 12, "chao visivel mais telhados")
		XCTAssertGreaterThan(r.ofKind(.parallelogram).count, 0, "paredes")
		XCTAssertEqual(r.ofKind(.image).filter { $0.textureId == "spr_game_car_00.png" }.count, 1)
		XCTAssertEqual(r.depth, 0)
	}

	func testGoldenGameHudFicaNaZonaSegura()
	{
		let r = recordScene(.game)
		//Vidas e pontos ficam em design puro; o rotulo do botao virtual de tiro
		//fica dentro da transformacao do proprio botao
		let texts = r.ofKind(.text)
		XCTAssertEqual(texts.filter { $0.transform.isIdentity }.count, 4, "vidas, pontos, recorde e a dica")
		XCTAssertEqual(texts.count, 6, "mais o rotulo FOGO e o MENU do botao de voltar")
		XCTAssertGreaterThanOrEqual(r.ofKind(.circle).count, 4, "stick e botao virtuais no HUD")
		XCTAssertEqual(r.ofKind(.pushCamera).count, 1)
		XCTAssertTrue(r.ofKind(.image).contains { $0.textureId == "spr_airplane.png" })
	}

	//O mesmo quadro no CoreGraphics: nada e cortado que o gravador desenha
	func testRendererCoreGraphicsCulaOQueEstaForaDoViewport()
	{
		let engine = SGEngine(width: 320, height: 180, offscreen: true)
		guard let cg = engine.renderer as? SGCoreGraphicsRenderer else { return XCTFail("renderer padrao") }
		let tex = SGImageManager.placeholder(width: 32, height: 32, id: "t")

		cg.begin(viewport: engine.viewport, clearColor: .black)
		cg.drawImage(tex, source: CGRect(x: 0, y: 0, width: 32, height: 32), position: SGVector2D(100, 100))
		cg.drawImage(tex, source: CGRect(x: 0, y: 0, width: 32, height: 32), position: SGVector2D(-500, -500))
		cg.end()

		XCTAssertEqual(cg.imageCalls, 1)
		XCTAssertEqual(cg.culledCalls, 1)
		XCTAssertNotNil(engine.windowManager?.currentImage())
	}
}

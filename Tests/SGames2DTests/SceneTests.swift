//Gerenciador de cenas (troca enfileirada, pre-carga, pilha com camera),
//arvore de nos (transformacao do pai, zIndex, interpolacao, snap, behaviors),
//tweens e o controlador de animacao.

import CoreGraphics
import XCTest
@testable import SGames2D
import SGames2DTesting

private final class CenaRastreada: SGLevel
{
	var eventos: [String] = []
	var passos = 0
	var imagens: [URL] = []
	//Troca pedida de dentro da logica, como uma cena real faz
	var pedirTroca: SGSceneKey?

	override func preloadImages() -> [URL] { return imagens }
	override func initScene() { eventos.append("init") }
	override func onEnter() { eventos.append("enter") }
	override func onExit() { eventos.append("exit") }
	override func onPause() { eventos.append("pause") }
	override func onResume() { eventos.append("resume") }

	override func execute()
	{
		passos += 1
		if let key = pedirTroca
		{
			pedirTroca = nil
			gameManager?.scenes.switchTo(key)
		}
	}
}

//Motor headless com duas cenas rastreadas
private struct Rig
{
	let engine: SGEngine
	let a: CenaRastreada
	let b: CenaRastreada
}

final class SceneTests: XCTestCase
{
	override func tearDown()
	{
		SGTimeManager.restart()
	}

	private func makeRig() -> Rig
	{
		let engine = SGEngine(width: 320, height: 180, offscreen: true)
		engine.clock = SGManualClock()
		engine.interpolatesFrames = false
		let a = CenaRastreada()
		let b = CenaRastreada()
		engine.scenes.registerInstance("a", a)
		engine.scenes.registerInstance("b", b)
		engine.start(with: "a")
		return Rig(engine: engine, a: a, b: b)
	}

	// ---- gerenciador -------------------------------------------------------------

	func testTrocaPedidaNumPassoEAplicadaNoInicioDoQuadroSeguinte()
	{
		let rig = makeRig()
		let engine = rig.engine
		let a = rig.a
		let b = rig.b
		XCTAssertEqual(a.eventos, ["init", "enter"])

		//A cena a pede a troca no primeiro passo deste quadro (3 passos): ela
		//termina o quadro; a troca acontece no inicio do proximo
		a.pedirTroca = "b"
		engine.tick(1.0 / 20.0)
		XCTAssertEqual(a.passos, 3)
		XCTAssertTrue(engine.currentLevel === a)
		XCTAssertTrue(engine.scenes.hasPending)

		engine.tick(1.0 / 60.0)   //no inicio deste quadro a troca acontece
		XCTAssertTrue(engine.currentLevel === b)
		XCTAssertEqual(a.eventos, ["init", "enter", "exit"])
		XCTAssertEqual(b.eventos, ["init", "enter"])
		XCTAssertEqual(b.passos, 1)
		XCTAssertEqual(engine.scenes.switchCount, 2)
	}

	func testFabricaCriaACenaNaPrimeiraVez()
	{
		let engine = SGEngine(width: 320, height: 180, offscreen: true)
		var criadas = 0
		engine.scenes.register("lazy") { criadas += 1; return CenaRastreada() }
		XCTAssertEqual(criadas, 0)
		engine.start(with: "lazy")
		XCTAssertEqual(criadas, 1)
		engine.scenes.switchTo("lazy")
		engine.tick(1.0 / 60.0)
		XCTAssertEqual(criadas, 1, "a instancia e reaproveitada")
	}

	func testPushPausaERestauraACamera()
	{
		let rig = makeRig()
		let engine = rig.engine
		let a = rig.a
		let b = rig.b
		engine.camera.zoom = 3
		engine.camera.position = SGVector2D(10, 20)
		engine.tick(1.0 / 60.0)
		XCTAssertEqual(a.passos, 1)

		engine.scenes.push("b")
		engine.tick(1.0 / 60.0)
		XCTAssertTrue(engine.currentLevel === b)
		XCTAssertEqual(a.eventos, ["init", "enter", "pause"])
		XCTAssertEqual(engine.camera.zoom, 1, "a cena empilhada comeca com a camera zerada")
		XCTAssertTrue(engine.scenes.canPop)

		engine.tick(1.0 / 60.0)
		XCTAssertEqual(a.passos, 1, "a cena de baixo nao anda")

		XCTAssertTrue(engine.scenes.pop())
		XCTAssertTrue(engine.currentLevel === a)
		XCTAssertEqual(a.eventos, ["init", "enter", "pause", "resume"], "sem novo init")
		XCTAssertEqual(b.eventos, ["init", "enter", "exit"])
		XCTAssertEqual(engine.camera.zoom, 3)
		XCTAssertEqual(engine.camera.position, SGVector2D(10, 20))
		XCTAssertFalse(engine.scenes.pop(), "na raiz nao ha o que desempilhar")
	}

	func testHandleBackDesempilhaOuDeixaACenaConsumir()
	{
		let engine = makeRig().engine
		XCTAssertFalse(engine.scenes.handleBack(), "raiz: ninguem consome")
		engine.scenes.push("b")
		engine.tick(1.0 / 60.0)
		XCTAssertTrue(engine.scenes.handleBack())
		XCTAssertEqual(engine.scenes.currentKey, "a")
	}

	func testPreCargaDecodificaForaDaThreadEMostraProgresso()
	{
		let rig = makeRig()
		let engine = rig.engine
		let a = rig.a
		let b = rig.b
		SGImageManager.free()
		let placeholder = SGImageManager.placeholder(width: 8, height: 8)
		let dir = FileManager.default.temporaryDirectory
		let urls = (0 ..< 3).map { dir.appendingPathComponent("sg_preload_\($0).png") }
		for url in urls
		{
			XCTAssertTrue(SGWindowManager.writePNG(placeholder.cgImage, to: url))
		}
		b.imagens = urls

		var progresso: [Double] = []
		engine.scenes.onLoadProgress = { progresso.append($0) }
		engine.scenes.switchTo("b")
		XCTAssertTrue(engine.scenes.isLoading)

		engine.tick(1.0 / 60.0)
		XCTAssertTrue(engine.currentLevel === a, "enquanto carrega, a cena velha segue")

		//As entregas chegam pela thread principal: roda o run loop ate acabar
		let deadline = Date().addingTimeInterval(5)
		while engine.scenes.isLoading && Date() < deadline
		{
			RunLoop.main.run(until: Date().addingTimeInterval(0.01))
		}
		XCTAssertFalse(engine.scenes.isLoading)
		XCTAssertEqual(progresso.last ?? 0, 1, accuracy: 1e-9)
		XCTAssertEqual(progresso.count, 3)
		XCTAssertNotNil(SGImageManager.cached(urls[0]))

		engine.tick(1.0 / 60.0)
		XCTAssertTrue(engine.currentLevel === b)
		for url in urls { try? FileManager.default.removeItem(at: url) }
	}

	func testPedidoNovoSubstituiOPendente()
	{
		let rig = makeRig()
		let engine = rig.engine
		let b = rig.b
		engine.scenes.switchTo("b")
		engine.scenes.switchTo("a")
		engine.tick(1.0 / 60.0)
		XCTAssertEqual(engine.scenes.currentKey, "a")
		XCTAssertTrue(b.eventos.isEmpty)
	}

	func testSetCurrentLevelPorIndiceContinuaValendo()
	{
		let engine = SGEngine(width: 320, height: 180, offscreen: true)
		let a = CenaRastreada()
		let b = CenaRastreada()
		engine.addLevel(a)
		engine.addLevel(b)
		engine.start(at: 1)
		XCTAssertTrue(engine.currentLevel === b)
		engine.setCurrentLevel(0)
		engine.tick(1.0 / 60.0)
		XCTAssertTrue(engine.currentLevel === a)
	}

	// ---- arvore de nos -----------------------------------------------------------

	func testFilhoHerdaATransformacaoDoPai()
	{
		let pai = SGNode()
		pai.position = SGVector2D(100, 50)
		pai.scale = SGVector2D(2, 2)
		let filho = SGNode()
		filho.position = SGVector2D(10, 0)
		pai.add(filho)

		let p = filho.worldPosition
		XCTAssertEqual(p.x, 120, accuracy: 1e-9)
		XCTAssertEqual(p.y, 50, accuracy: 1e-9)
		XCTAssertTrue(filho.parent === pai)
	}

	func testFilhosDesenhamPorZIndexEstavel()
	{
		let r = SGRecordingRenderer()
		let v = SGViewport(screenSize: CGSize(width: 1920, height: 1080))
		let root = SGNode()
		let atras = SGRectangleNode(size: SGVector2D(10, 10), paint: .fill(.white), name: "atras")
		let frente = SGRectangleNode(size: SGVector2D(10, 10), paint: .fill(.black), name: "frente")
		let meio = SGRectangleNode(size: SGVector2D(10, 10), paint: .fill(.white), name: "meio")
		frente.zIndex = 5
		root.add(frente)
		root.add(atras)
		root.add(meio)
		atras.zIndex = -1

		r.begin(viewport: v, clearColor: .black)
		root.render(r)
		r.end()

		let rects = r.ofKind(.rect).map { $0.arguments }
		XCTAssertEqual(rects.count, 3)
		XCTAssertTrue(rects[0].contains("#FFFFFFFF"))   //atras (-1)
		XCTAssertTrue(rects[1].contains("#FFFFFFFF"))   //meio (0)
		XCTAssertTrue(rects[2].contains("#FF000000"))   //frente (5)
		XCTAssertEqual(r.depth, 0)
	}

	func testInterpolacaoEntrePassosESnap()
	{
		let node = SGNode()
		node.position = SGVector2D(0, 0)
		node.velocity = SGVector2D(60, 0)

		node.update(1)   //passo: anterior (0,0), atual (60,0)
		XCTAssertEqual(node.interpolatedTransform(0.5).position.x, 30, accuracy: 1e-9)
		XCTAssertEqual(node.interpolatedTransform(1).position.x, 60, accuracy: 1e-9)

		node.snapTransform()
		XCTAssertEqual(node.interpolatedTransform(0.5).position.x, 60, "sem anterior, desenha onde esta")

		node.update(1)
		node.visible = false
		node.position = SGVector2D(0, 0)
		node.visible = true
		XCTAssertEqual(node.interpolatedTransform(0.5).position.x, 0, "reaparecer nao desliza")
	}

	func testRenderDoNoUsaAInterpolacaoDoRenderer()
	{
		let r = SGRecordingRenderer()
		let v = SGViewport(screenSize: CGSize(width: 1920, height: 1080))
		let node = SGNode()
		node.velocity = SGVector2D(100, 0)
		node.update(1)

		r.interpolation = 0.25
		r.begin(viewport: v, clearColor: .black)
		node.render(r)
		r.end()
		XCTAssertTrue(r.ofKind(.pushTransform).first?.arguments.hasPrefix("translation=(25, 0)") ?? false)
	}

	func testBehaviorRecebeODono()
	{
		final class Gira: SGBehavior
		{
			override func update(_ dt: TimeInterval) { owner?.rotation += dt }
		}
		let node = SGNode()
		let gira = Gira()
		node.addBehavior(gira)
		XCTAssertTrue(gira.owner === node)
		XCTAssertNotNil(node.behavior(Gira.self))
		node.update(0.5)
		XCTAssertEqual(node.rotation, 0.5, accuracy: 1e-9)
		node.removeBehavior(gira)
		XCTAssertNil(node.behavior(Gira.self))
		node.update(0.5)
		XCTAssertEqual(node.rotation, 0.5, accuracy: 1e-9)
	}

	func testSpriteEUmNoComAApiHerdada()
	{
		let sprite = SGSprite(nil, 1, 1)
		sprite.position.setXY(10, 20)
		sprite.zoom.setXY(2, 2)
		sprite.angle = 1
		XCTAssertEqual(sprite.transform.position, SGVector2D(10, 20))
		XCTAssertEqual(sprite.scale, SGVector2D(2, 2))
		XCTAssertEqual(sprite.rotation, 1, accuracy: 1e-9)
		let node: SGNode = sprite
		XCTAssertEqual(node.position, sprite.position)
	}

	// ---- tweens -------------------------------------------------------------------

	func testTweenInterpolaComEasingEDispara()
	{
		let tweens = SGTweenManager()
		var valores: [Double] = []
		var completo = 0
		tweens.value(from: 0, to: 100, duration: 1, easing: .linear, { valores.append($0) }, onComplete: { completo += 1 })

		tweens.update(0.25)
		tweens.update(0.25)
		tweens.update(0.5)
		tweens.update(1)
		XCTAssertEqual(valores, [25, 50, 100])
		XCTAssertEqual(completo, 1)
		XCTAssertEqual(tweens.count, 0)
	}

	func testTweenComAtrasoEVetor()
	{
		let tweens = SGTweenManager()
		var ultimo = SGVector2D.zero
		tweens.vector(from: .zero, to: SGVector2D(10, 20), duration: 1, delay: 0.5, easing: .quadOut) { ultimo = $0 }
		tweens.update(0.5)
		XCTAssertEqual(ultimo, .zero, "durante o atraso nada muda")
		tweens.update(0.5)
		XCTAssertEqual(ultimo.x, 10 * SGEasing.quadOut.apply(0.5), accuracy: 1e-9)
	}

	func testEasingsComecamEm0ETerminamEm1()
	{
		let all: [SGEasing] = [.linear, .quadIn, .quadOut, .quadInOut, .cubicIn, .cubicOut, .cubicInOut,
		                       .sineIn, .sineOut, .sineInOut, .backIn, .backOut, .bounceOut, .elasticOut]
		for e in all
		{
			XCTAssertEqual(e.apply(0), 0, accuracy: 1e-9, "\(e)")
			XCTAssertEqual(e.apply(1), 1, accuracy: 1e-9, "\(e)")
		}
	}

	func testTweenCriadoDentroDoCallbackCorreNoProximoPasso()
	{
		let tweens = SGTweenManager()
		var segundo = 0
		tweens.value(from: 0, to: 1, duration: 0.1, { _ in }, onComplete: {
			tweens.value(from: 0, to: 1, duration: 0.1) { _ in segundo += 1 }
		})
		tweens.update(0.1)
		XCTAssertEqual(tweens.count, 1)
		XCTAssertEqual(segundo, 0)
		tweens.update(0.1)
		XCTAssertEqual(segundo, 1)
	}

	// ---- controlador de animacao ---------------------------------------------------

	func testControladorTocaANomeEAvisaOFim()
	{
		let controller = SGAnimationController()
		let andar = SGAnimation([0, 1])
		andar.setFPS(10)
		let morrer = SGAnimation([2, 3])
		morrer.setLoop(false)
		morrer.setFPS(10)
		controller.add(andar, name: "andar")
		controller.add(morrer, name: "morrer")
		XCTAssertEqual(controller.current, 0, "a primeira toca sozinha")

		var fins = 0
		controller.onComplete = { _ in fins += 1 }
		SGTimeManager.setCurrentFrameTime(100)

		controller.play("morrer")
		XCTAssertEqual(controller.frame, 2)
		controller.update()
		XCTAssertEqual(controller.frame, 3)
		XCTAssertEqual(fins, 0)
		controller.update()
		XCTAssertTrue(controller.isFinished)
		XCTAssertEqual(fins, 1)
		controller.update()
		XCTAssertEqual(fins, 1, "avisa uma vez so")

		controller.play("morrer", restart: true)
		XCTAssertFalse(controller.isFinished)
		XCTAssertEqual(controller.frame, 2)
	}
}

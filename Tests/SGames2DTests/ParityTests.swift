//O que veio dos motores Dart e Java: camera que se antecipa, pintura no chao,
//caixa girada, primeiro intervalo de uma cena, comportamentos prontos, tinta,
//colisao do sprite com a camada, espacamento de letra e texto digitado.

import CoreGraphics
import Metal
import XCTest
@testable import SGames2D
import SGames2DHost
import SGames2DTesting

private final class CenaQueConta: SGLevel
{
	var passos = 0
	override func execute() { passos += 1 }
}

final class ParityTests: XCTestCase
{
	override func tearDown()
	{
		SGTimeManager.restart()
	}

	private func viewport(_ width: Double, _ height: Double) -> SGViewport
	{
		return SGViewport(designSize: CGSize(width: width, height: height), screenSize: CGSize(width: width, height: height))
	}

	private func sheet(_ size: Int, rows: Int, columns: Int) -> SGSpriteSheet
	{
		return SGSpriteSheet(SGImageManager.placeholder(width: size, height: size, id: "t"), rows: rows, columns: columns)
	}

	// ---- camera -------------------------------------------------------------

	func testCameraQueSeAntecipaMantemOAlvoNoCentro()
	{
		let dt = 1.0 / 60
		let velocity = SGVector2D(480, -120)
		let lead = SGCamera.steadyLead(smoothing: 0.18, dt: dt)

		func lag(lead: TimeInterval) -> Double
		{
			let camera = SGCamera(viewport: viewport(1920, 1080))
			var target = camera.position
			for _ in 0 ..< 300
			{
				target += velocity * dt
				camera.follow(target, smoothing: 0.18, velocity: velocity, lead: lead)
			}
			return (target - camera.position).length
		}

		XCTAssertGreaterThan(lag(lead: 0), 30, "so perseguindo, fica para tras")
		XCTAssertLessThan(lag(lead: lead), 0.001, "em rumo constante o atraso some")
	}

	// ---- caixa girada ---------------------------------------------------------

	func testObbNaoColideComOArDosCantos()
	{
		let car = SGObb(center: SGVector2D(0, 0), halfWidth: 70, halfHeight: 30, rotation: .pi / 4)
		let other = SGObb(center: SGVector2D(75, -75), halfWidth: 20, halfHeight: 20)
		XCTAssertTrue(car.bounds.overlaps(SGAabb(center: SGVector2D(75, -75), width: 40, height: 40)),
		              "a caixa alinhada acusa")
		XCTAssertFalse(car.overlaps(other), "a girada nao")
		XCTAssertNil(car.separation(from: other))
		XCTAssertTrue(car.overlaps(SGObb(center: SGVector2D(55, 55), halfWidth: 10, halfHeight: 10)))
	}

	func testObbSeparaPeloMenorEixo()
	{
		let a = SGObb(center: SGVector2D(0, 0), halfWidth: 50, halfHeight: 20, rotation: 0.4)
		let b = SGObb(center: SGVector2D(60, 30), halfWidth: 40, halfHeight: 25, rotation: -0.7)
		guard let out = a.separation(from: b) else { return XCTFail("deviam se cruzar") }
		XCTAssertFalse(a.translated(out * 1.0001).overlaps(b))
		XCTAssertTrue(a.translated(out * 0.99).overlaps(b), "e o menor deslocamento, nao um exagero")
		XCTAssertLessThan(out.x, 0, "afasta-se da outra")

		let wall = SGObb(SGAabb(0, 0, 100, 100))
		let touching = SGObb(SGAabb(100, 0, 200, 100))
		XCTAssertFalse(wall.overlaps(touching), "bordas que se tocam nao contam")
		XCTAssertTrue(a.contains(SGVector2D(45 * cos(0.4), 45 * sin(0.4))))
		XCTAssertFalse(a.contains(SGVector2D(45, -10)))
	}

	// ---- pintura no chao --------------------------------------------------------

	func testPinturaNoChaoFicaEntreOChaoEOsPredios()
	{
		for projection in [SGTopDownProjection(perspective: 0.12, wallFrame: 1), SGOrthoProjection()]
		{
			let layer = SGTileLayer(map: SGTileMap(columns: 4, rows: 4, fill: 0), tileset: sheet(64, rows: 2, columns: 2),
			                        projection: projection)
			layer.setHeightByCell(0, 0, 3)
			let actor = SGRectangleNode(size: SGVector2D(10, 10), paint: .fill(.white))
			layer.actors = [actor]
			layer.groundPainter = { _, renderer in renderer.drawCircle(center: SGVector2D(64, 64), radius: 20, .fill(.white)) }

			let r = SGRecordingRenderer()
			r.begin(viewport: viewport(128, 128), clearColor: .black)
			layer.render(r)
			r.end()

			let kinds = r.drawCalls.map { $0.kind }
			guard let mark = kinds.firstIndex(of: .circle) else { return XCTFail("nao pintou") }
			XCTAssertEqual(kinds.filter { $0 == .circle }.count, 1)
			XCTAssertEqual(Set(kinds[..<mark]), [.imageRect], "antes, so o chao")
			XCTAssertTrue(kinds[mark...].contains(.rect), "o ator vem depois")
			if projection is SGTopDownProjection { XCTAssertTrue(kinds[mark...].contains(.parallelogram), "e as paredes") }
		}
	}

	// ---- relogio -----------------------------------------------------------------

	func testPrimeiroIntervaloDeUmaCenaValeUmPassoNoMaximo()
	{
		let engine = SGEngine(width: 320, height: 180, offscreen: true)
		let a = CenaQueConta(), b = CenaQueConta()
		engine.addLevel(a)
		engine.addLevel(b)
		engine.start()
		engine.stepOnce()

		engine.setCurrentLevel(1)
		engine.tick(engine.fixedDeltaTime)
		XCTAssertTrue(engine.currentLevel === b)
		let before = b.passos
		engine.tick(0.2)
		XCTAssertLessThanOrEqual(b.passos - before, 1, "a carga de 200 ms nao vira cinco passos")
		engine.tick(engine.fixedDeltaTime * 3)
		XCTAssertGreaterThanOrEqual(b.passos - before, 3, "dali em diante o tempo real vale de novo")
	}

	// ---- comportamentos --------------------------------------------------------------

	func testParallaxDeslizaPelaFracaoDaCamera()
	{
		let camera = SGCamera(viewport: viewport(200, 100))
		let node = SGNode()
		node.addBehavior(SGParallaxBehavior(camera: camera, factor: SGVector2D(0.25, 1), offset: SGVector2D(10, 5)))
		camera.position = SGVector2D(400, 80)
		node.update(0.1)
		XCTAssertEqual(node.position, SGVector2D(310, 5))
	}

	func testPatrulhaVaiEVoltaEOlhaParaOndeAnda()
	{
		let sprite = SGSprite(image: SGImageManager.placeholder(width: 8, height: 8, id: "p"))
		let patrol = SGPatrolBehavior(minX: 0, maxX: 100, speed: 100, pauseAtEnds: 0.2)
		var turns: [Int] = []
		patrol.onTurn = { turns.append($0) }
		sprite.addBehavior(patrol)
		XCTAssertFalse(sprite.flipX)

		var positions: [Double] = []
		for _ in 0 ..< 30
		{
			sprite.update(0.1)
			positions.append(sprite.position.x)
		}
		XCTAssertEqual(positions.max(), 100)
		XCTAssertEqual(positions.min(), 0)
		XCTAssertEqual(positions[10], 100, accuracy: 1e-9, "espera na ponta")
		XCTAssertEqual(turns, [-1, 1])
		XCTAssertFalse(sprite.flipX)
	}

	// ---- sprite -------------------------------------------------------------------------

	func testSpriteContraCamadaECirculo()
	{
		let map = SGTileMap(columns: 4, rows: 4)
		map.set(2, 2, 1)
		let layer = SGTileLayer(map: map, tileset: sheet(64, rows: 2, columns: 2), wrap: false)
		layer.position = SGVector2D(100, 0)
		let sprite = SGSprite(image: SGImageManager.placeholder(width: 20, height: 20, id: "s"))
		sprite.position = SGVector2D(100 + 60, 60)
		XCTAssertTrue(sprite.collides(with: layer))
		XCTAssertFalse(sprite.collides(with: layer, isSolid: { $0 != 1 }))
		XCTAssertFalse(sprite.collides(with: layer, box: SGAabb(center: sprite.position, width: 4, height: 4)))

		let other = SGSprite(image: SGImageManager.placeholder(width: 20, height: 20, id: "o"))
		other.position = sprite.position + SGVector2D(15, 15)
		XCTAssertTrue(sprite.collide(other), "as caixas se cruzam")
		XCTAssertFalse(sprite.collideCircle(other), "os circulos nao")
	}

	private func whiteImage() -> SGImage
	{
		let g = CGContext(data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
		                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
		g.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
		g.fill(CGRect(x: 0, y: 0, width: 8, height: 4))   //metade de baixo; a de cima e transparente
		return SGImage(cgImage: g.makeImage()!, id: "branca")
	}

	private func drawTinted(_ renderer: SGRenderer)
	{
		renderer.begin(viewport: viewport(8, 8), clearColor: SGColor(red: 0, green: 0, blue: 1))
		renderer.drawImage(whiteImage(), source: CGRect(x: 0, y: 0, width: 8, height: 8), position: .zero, anchor: .zero,
		                   tint: SGColor(red: 1, green: 0.5, blue: 0))
		renderer.end()
	}

	func testTintaMultiplicaACorNoCoreGraphics() throws
	{
		let window = SGWindowManager(width: 8, height: 8, offscreen: true)
		drawTinted(SGCoreGraphicsRenderer(window: window))
		let image = try XCTUnwrap(window.context.makeImage())
		let pixels = try XCTUnwrap(SGImage(cgImage: image).readRGBA())
		var orange = 0
		var blue = 0
		for i in stride(from: 0, to: pixels.count, by: 4)
		{
			let r = Int(pixels[i]), g = Int(pixels[i + 1]), b = Int(pixels[i + 2])
			if r > 250 && b < 4 && abs(g - 128) < 4 { orange += 1 }
			if r < 4 && b > 250 { blue += 1 }
		}
		XCTAssertEqual(orange, 32, "metade laranja")
		XCTAssertEqual(blue, 32, "o transparente continua transparente")
	}

	func testTintaMultiplicaACorNoMetal() throws
	{
		guard let device = MTLCreateSystemDefaultDevice(), let r = SGMetalRenderer(device: device) else
		{
			throw XCTSkip("sem GPU Metal nesta maquina")
		}
		r.useOffscreenTarget(width: 8, height: 8)
		drawTinted(r)
		let opaque = try XCTUnwrap(r.offscreenPixel(x: 4, y: 6))
		XCTAssertTrue(opaque.r > 250 && abs(opaque.g - 128) < 4 && opaque.b < 4, "\(opaque)")
		let clear = try XCTUnwrap(r.offscreenPixel(x: 4, y: 1))
		XCTAssertTrue(clear.r < 4 && clear.b > 250, "\(clear)")
	}

	// ---- texto ---------------------------------------------------------------------------

	func testEspacamentoDeLetraAlargaOTexto()
	{
		let plain = SGTextStyle(fontSize: 40)
		let wide = plain.with(letterSpacing: 5)
		XCTAssertEqual(SGText.measure("abcd", style: wide).width, SGText.measure("abcd", style: plain).width + 20, accuracy: 0.5)
	}

	func testTextoDigitadoValeUmPassoSo()
	{
		let input = SGInputState()
		input.onText("a")
		input.onText("b")
		input.beginFrame()
		XCTAssertEqual(input.snapshot.text, "ab")
		input.beginStep()
		XCTAssertEqual(input.snapshot.text, "")
		input.beginFrame()
		XCTAssertEqual(input.snapshot.text, "")
	}
}

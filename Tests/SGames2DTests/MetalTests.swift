//O backend Metal atras do mesmo contrato: renderiza offscreen numa textura
//legivel e confere os pixels (limpeza, tarjas, retangulo, imagem com filtro
//nearest, clip por scissor e por stencil, texto, cull e batching). Pula
//quando a maquina nao tem GPU Metal (runner de CI).

import CoreGraphics
import Metal
import XCTest
@testable import Game
@testable import SGames2D
import SGames2DHost

final class MetalTests: XCTestCase
{
	private var renderer: SGMetalRenderer!
	private var viewport: SGViewport!

	//Alvo 384x216 pixels para um design 1920x1080 (escala 0,2), sem tarjas
	private let width = 384
	private let height = 216

	override func setUpWithError() throws
	{
		guard let device = MTLCreateSystemDefaultDevice(), let r = SGMetalRenderer(device: device) else
		{
			throw XCTSkip("sem GPU Metal nesta maquina")
		}
		renderer = r
		renderer.useOffscreenTarget(width: width, height: height)
		viewport = SGViewport(screenSize: CGSize(width: width, height: height))
	}

	private func pixel(_ x: Int, _ y: Int) -> SGPixel
	{
		return renderer.offscreenPixel(x: x, y: y) ?? SGPixel(r: -1, g: -1, b: -1, a: -1)
	}

	private func assertColor(_ x: Int, _ y: Int, _ r: Int, _ g: Int, _ b: Int, tolerance: Int = 3,
	                         _ message: String = "", file: StaticString = #filePath, line: UInt = #line)
	{
		let p = pixel(x, y)
		XCTAssertTrue(abs(p.r - r) <= tolerance && abs(p.g - g) <= tolerance && abs(p.b - b) <= tolerance,
		              "pixel (\(x), \(y)) = \(p), esperado (\(r), \(g), \(b)) \(message)", file: file, line: line)
	}

	//Design (x, y) -> pixel do alvo
	private func px(_ x: Double, _ y: Double) -> (Int, Int)
	{
		let p = viewport.designToScreen(SGVector2D(x, y))
		return (Int(p.x), Int(p.y))
	}

	func testLimpaComACorDaCenaEDesenhaRetangulo()
	{
		renderer.begin(viewport: viewport, clearColor: SGColor(red: 0, green: 0, blue: 1))
		renderer.drawRect(CGRect(x: 100, y: 100, width: 400, height: 300), .fill(SGColor(red: 1, green: 0, blue: 0)))
		renderer.end()

		let c = px(1500, 900)
		assertColor(c.0, c.1, 0, 0, 255, "fundo azul")
		let r = px(300, 250)
		assertColor(r.0, r.1, 255, 0, 0, "retangulo vermelho")
		XCTAssertEqual(renderer.drawCalls, 1, "fundo e retangulo sao a mesma textura branca: um draw")
	}

	func testTarjasNoFitComProporcaoDiferente()
	{
		//Alvo quadrado: barras em cima e embaixo
		renderer.useOffscreenTarget(width: 200, height: 200)
		let square = SGViewport(screenSize: CGSize(width: 200, height: 200))
		renderer.begin(viewport: square, clearColor: SGColor(red: 0, green: 1, blue: 0))
		renderer.end()
		XCTAssertEqual(renderer.offscreenPixel(x: 100, y: 5), SGPixel(r: 0, g: 0, b: 0, a: 255), "tarja preta")
		XCTAssertEqual(renderer.offscreenPixel(x: 100, y: 100), SGPixel(r: 0, g: 255, b: 0, a: 255), "design verde")
	}

	func testImagemComFiltroNearestECull()
	{
		//Xadrez magenta/preto de 16x16 (quadrados de 8) ampliado 10x: bordas nitidas
		let image = SGImageManager.placeholder(width: 16, height: 16, id: "xadrez")
		renderer.begin(viewport: viewport, clearColor: .black)
		renderer.drawImage(image, source: CGRect(x: 0, y: 0, width: 16, height: 16), position: SGVector2D(400, 400),
		                   anchor: .zero, scale: SGVector2D(10, 10))
		renderer.drawImage(image, source: CGRect(x: 0, y: 0, width: 16, height: 16), position: SGVector2D(-5000, -5000))
		renderer.end()

		let a = px(420, 420)   //primeiro quadrado (magenta)
		assertColor(a.0, a.1, 255, 0, 255)
		let b = px(500, 420)   //segundo quadrado (preto)
		assertColor(b.0, b.1, 0, 0, 0)
		XCTAssertEqual(renderer.culledCalls, 1, "a imagem fora do viewport nem vira vertices")
	}

	func testClipPorScissorEPorStencil()
	{
		renderer.begin(viewport: viewport, clearColor: .black)

		//Scissor: so a metade esquerda do retangulo verde aparece
		renderer.pushClipRect(CGRect(x: 0, y: 0, width: 960, height: 1080))
		renderer.drawRect(CGRect(x: 600, y: 200, width: 800, height: 200), .fill(SGColor(red: 0, green: 1, blue: 0)))
		renderer.pop()

		//Stencil: um triangulo recorta um retangulo branco grande
		renderer.pushClipPolygon([SGVector2D(200, 900), SGVector2D(800, 900), SGVector2D(500, 600)])
		renderer.drawRect(CGRect(x: 0, y: 500, width: 1920, height: 500), .fill(.white))
		renderer.pop()

		//Fora de qualquer clip, tudo volta a aparecer
		renderer.drawRect(CGRect(x: 1600, y: 50, width: 200, height: 100), .fill(SGColor(red: 1, green: 1, blue: 0)))
		renderer.end()

		let inside = px(700, 300)
		assertColor(inside.0, inside.1, 0, 255, 0, "dentro do scissor")
		let outside = px(1200, 300)
		assertColor(outside.0, outside.1, 0, 0, 0, "fora do scissor: nada")

		let inTriangle = px(500, 850)
		assertColor(inTriangle.0, inTriangle.1, 255, 255, 255, "dentro do triangulo")
		let outTriangle = px(1500, 850)
		assertColor(outTriangle.0, outTriangle.1, 0, 0, 0, "fora do triangulo, dentro do retangulo: recortado")

		let after = px(1700, 100)
		assertColor(after.0, after.1, 255, 255, 0, "depois do pop, sem clip")
	}

	func testPoligonoConcavoPreencheSoOPoligono()
	{
		//Um L cujo primeiro vertice nao enxerga o poligono inteiro: um leque a
		//partir dele pintaria o canto de fora (a reentrancia). O clip por
		//stencil passa pelo mesmo caminho
		let l = [SGVector2D(700, 400), SGVector2D(400, 400), SGVector2D(400, 700),
		         SGVector2D(100, 700), SGVector2D(100, 100), SGVector2D(700, 100)]
		renderer.begin(viewport: viewport, clearColor: .black)
		renderer.drawPolygon(l, SGPaint.fill(SGColor(argb: 0xFF00FF00)))
		renderer.pushClipPolygon(l.map { $0 + SGVector2D(900, 0) })
		renderer.drawRect(CGRect(x: 900, y: 0, width: 800, height: 800), SGPaint.fill(SGColor(argb: 0xFFFF0000)))
		renderer.pop()
		renderer.end()

		let inside = px(250, 250)
		assertColor(inside.0, inside.1, 0, 255, 0, "dentro do L")
		let notch = px(450, 560)
		assertColor(notch.0, notch.1, 0, 0, 0, "a reentrancia fica de fora")
		let clipInside = px(1150, 250)
		assertColor(clipInside.0, clipInside.1, 255, 0, 0, "dentro do clip")
		let clipNotch = px(1350, 560)
		assertColor(clipNotch.0, clipNotch.1, 0, 0, 0, "o clip tambem respeita a reentrancia")
	}

	func testCameraEPilhaMovemODesenho()
	{
		let camera = SGCamera(viewport: viewport)
		camera.zoom = 2
		camera.lookAt(SGVector2D(480, 270))   //mundo 960x540 na tela inteira

		renderer.begin(viewport: viewport, clearColor: .black)
		renderer.pushCamera(camera)
		renderer.pushTransform(translation: SGVector2D(100, 100))
		renderer.drawRect(CGRect(x: 0, y: 0, width: 50, height: 50), .fill(SGColor(red: 1, green: 0, blue: 0)))
		renderer.pop()
		renderer.pop()
		renderer.end()

		//Mundo (125, 125) -> design (250, 250)
		let p = px(250, 250)
		assertColor(p.0, p.1, 255, 0, 0)
		let q = px(400, 400)
		assertColor(q.0, q.1, 0, 0, 0)
	}

	func testTextoProduzPixelsEUsaCache()
	{
		renderer.begin(viewport: viewport, clearColor: .black)
		renderer.drawText("HUD", at: SGVector2D(100, 100), style: SGTextStyle(fontSize: 200, color: .white, bold: true))
		renderer.end()

		guard let read = renderer.readOffscreenPixels() else { return XCTFail("sem alvo") }
		var lit = 0
		for i in stride(from: 0, to: read.pixels.count, by: 4) where read.pixels[i + 2] > 128 { lit += 1 }
		XCTAssertGreaterThan(lit, 50, "as letras acenderam pixels")
		XCTAssertEqual(renderer.measureText("HUD", style: .hud).y, SGText.measure("HUD", style: .hud).height)

		renderer.begin(viewport: viewport, clearColor: .black)
		renderer.drawText("HUD", at: SGVector2D(100, 100), style: SGTextStyle(fontSize: 200, color: .white, bold: true))
		renderer.end()
		XCTAssertEqual(renderer.drawCalls, 2, "fundo + texto")
	}

	func testBatchingJuntaSpritesDaMesmaTextura()
	{
		let image = SGImageManager.placeholder(width: 8, height: 8, id: "s")
		renderer.begin(viewport: viewport, clearColor: .black)
		for i in 0 ..< 100
		{
			renderer.drawImage(image, source: CGRect(x: 0, y: 0, width: 8, height: 8), position: SGVector2D(Double(i) * 15, 500))
		}
		renderer.end()
		XCTAssertEqual(renderer.drawCalls, 2, "fundo + 100 sprites num unico draw")
		XCTAssertEqual(renderer.vertexCount, 6 + 100 * 6)
	}

	func testOMotorInteiroDesenhaComMetal()
	{
		let engine = SGEngine(width: width, height: height, offscreen: true, services: SGEngineServices(storage: SGMemoryKeyValueStore()))
		engine.renderer = renderer
		registerScenes(engine)
		engine.setCurrentLevel(Cena.menu.rawValue)
		awaitLoading(engine)   //o menu pre-carrega a mira
		engine.stepOnce()

		//Fundo verde-escuro do menu (#10261D) e o titulo azul no topo
		let c = viewport.designToScreen(SGVector2D(100, 1000))
		assertColor(Int(c.x), Int(c.y), 16, 38, 29, "fundo do menu")
		XCTAssertGreaterThan(renderer.drawCalls, 1)
	}
}

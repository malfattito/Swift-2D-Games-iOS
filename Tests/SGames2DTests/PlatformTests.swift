//Transicoes de cena e os hosts de plataforma: no macOS, a superficie AppKit
//com teclado e mouse e o host inteiro subindo sem janela.

import CoreGraphics
import XCTest
@testable import Game
@testable import SGames2D
import SGames2DHost
import SGames2DTesting

private final class CenaVazia: SGLevel
{
	var passos = 0
	override func execute() { passos += 1 }
}

final class PlatformTests: XCTestCase
{
	override func tearDown()
	{
		SGTimeManager.restart()
	}

	// ---- transicoes ------------------------------------------------------------------

	func testFadeCobreTrocaNoMeioERevela()
	{
		let engine = SGEngine(width: 320, height: 180, offscreen: true, services: SGEngineServices(storage: SGMemoryKeyValueStore()))
		engine.interpolatesFrames = false
		let a = CenaVazia()
		let b = CenaVazia()
		engine.scenes.registerInstance("a", a)
		engine.scenes.registerInstance("b", b)
		engine.start(with: "a")

		engine.scenes.switchTo("b", transition: .fade(duration: 1.0))
		XCTAssertTrue(engine.scenes.isTransitioning)
		XCTAssertEqual(engine.scenes.overlayAlpha, 0)

		//0,25 s: metade da ida; a cena velha continua
		for _ in 0 ..< 15 { engine.tick(1.0 / 60.0) }
		XCTAssertEqual(engine.scenes.overlayAlpha, 0.5, accuracy: 0.05)
		XCTAssertTrue(engine.currentLevel === a)
		XCTAssertGreaterThan(a.passos, 10)

		//0,5 s: coberta; a troca acontece no quadro seguinte
		for _ in 0 ..< 16 { engine.tick(1.0 / 60.0) }
		XCTAssertEqual(engine.scenes.overlayAlpha, 1, accuracy: 0.05)
		XCTAssertTrue(engine.currentLevel === b)

		//1,0 s: revelada e encerrada
		for _ in 0 ..< 31 { engine.tick(1.0 / 60.0) }
		XCTAssertEqual(engine.scenes.overlayAlpha, 0)
		XCTAssertFalse(engine.scenes.isTransitioning)
		XCTAssertGreaterThan(b.passos, 20)
	}

	func testCoberturaEDesenhadaPorCimaDoHud()
	{
		let engine = SGEngine(width: 320, height: 180, offscreen: true, services: SGEngineServices(storage: SGMemoryKeyValueStore()))
		let recorder = SGRecordingRenderer()
		engine.renderer = recorder
		engine.interpolatesFrames = false
		engine.scenes.registerInstance("a", CenaVazia())
		engine.scenes.registerInstance("b", CenaVazia())
		engine.start(with: "a")
		engine.scenes.switchTo("b", transition: .fade(duration: 1.0, color: SGColor(red: 1, green: 0, blue: 0)))
		for _ in 0 ..< 14 { engine.tick(1.0 / 60.0) }
		recorder.clearCalls()
		engine.tick(1.0 / 60.0)

		let rects = recorder.ofKind(.rect)
		XCTAssertEqual(rects.count, 1)
		XCTAssertTrue(rects[0].arguments.contains("[0 0 1920 1080] fill(#"))
		XCTAssertTrue(rects[0].arguments.hasSuffix("FF0000)"), "cor da transicao com alfa")
	}

	func testTrocaSemTransicaoNaoCobre()
	{
		let engine = SGEngine(width: 320, height: 180, offscreen: true, services: SGEngineServices(storage: SGMemoryKeyValueStore()))
		engine.interpolatesFrames = false
		engine.scenes.registerInstance("a", CenaVazia())
		engine.scenes.registerInstance("b", CenaVazia())
		engine.start(with: "a")
		engine.scenes.switchTo("b")
		engine.tick(1.0 / 60.0)
		XCTAssertEqual(engine.scenes.currentKey, "b")
		XCTAssertFalse(engine.scenes.isTransitioning)
	}

	// ---- macOS -------------------------------------------------------------------------

	#if os(macOS)
	func testSuperficieMacMapeiaTecladoEMouse()
	{
		let surface = SGSurfaceViewMac(frame: NSRect(x: 0, y: 0, width: 960, height: 540))
		let touch = SGTouchScreen()
		let input = SGInputState()
		let viewport = SGViewport(screenSize: CGSize(width: 960, height: 540))
		surface.touchScreen = touch
		surface.input = input
		surface.viewport = viewport

		XCTAssertEqual(SGSurfaceViewMac.key(for: 123), .arrowLeft)
		XCTAssertEqual(SGSurfaceViewMac.key(for: 49), .space)
		XCTAssertEqual(SGSurfaceViewMac.key(for: 13), .keyW)
		XCTAssertNil(SGSurfaceViewMac.key(for: 200))

		surface.handleKey(code: 124, down: true)
		input.beginFrame()
		XCTAssertTrue(input.snapshot.isDown(.arrowRight))
		XCTAssertTrue(input.capabilities.hasKeyboard)
		XCTAssertEqual(SGInputMap.standard().horizontal(input.snapshot), 1)
		surface.handleKey(code: 124, down: false)
		input.beginFrame()
		XCTAssertTrue(input.snapshot.wasReleased(.arrowRight))
	}

	func testHostMacSobeSemJanelaEDesenha()
	{
		let surface = SGSurfaceViewMac(frame: NSRect(x: 0, y: 0, width: 640, height: 360))
		setenv("SG_RENDERER", "cg", 1)
		let host = SGGameHostMac(surface: surface) { engine in
			engine.services.storage = SGMemoryKeyValueStore()
			registerScenes(engine)
		}
		unsetenv("SG_RENDERER")
		host.start(at: Cena.menu.rawValue)
		XCTAssertTrue(host.engine.isRunning)
		XCTAssertFalse(host.engine.input.capabilities.hasTouch)
		XCTAssertTrue(host.engine.input.capabilities.hasKeyboard)

		//Um passo: o menu desenha
		awaitLoading(host.engine)
		host.engine.stepOnce()
		XCTAssertNotNil(host.engine.windowManager?.currentImage())
		XCTAssertEqual(host.engine.viewport.scale, 360.0 / 1080.0, accuracy: 1e-9)

		host.pause()
		XCTAssertTrue(host.engine.isPaused)
		host.resume()
		XCTAssertFalse(host.engine.isPaused)
		host.stop()
	}
	#endif
}

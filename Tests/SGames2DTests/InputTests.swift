//Entrada por acoes: bordas por passo, mapa (teclas, eixos, inclinacao),
//supressao ao trocar de cena, grupo de foco, inclinacao, sacudida, controles
//virtuais e a acao "voltar" global.

import CoreGraphics
import XCTest
@testable import SGames2D

private final class CenaEntrada: SGLevel
{
	var tiros = 0
	var horizontais: [Double] = []
	var backs = 0
	var consomeBack = false

	override func execute()
	{
		if justPressed(.fire) { tiros += 1 }
		horizontais.append(actions.horizontal(input))
	}

	override func onBack() -> Bool
	{
		backs += 1
		return consomeBack
	}
}

final class InputTests: XCTestCase
{
	override func tearDown()
	{
		SGTimeManager.restart()
	}

	private func makeEngine() -> (SGEngine, CenaEntrada)
	{
		let engine = SGEngine(width: 320, height: 180, offscreen: true)
		engine.clock = SGManualClock()
		engine.interpolatesFrames = false
		let cena = CenaEntrada()
		engine.scenes.registerInstance("a", cena)
		engine.start(with: "a")
		return (engine, cena)
	}

	// ---- estado e snapshot ---------------------------------------------------------

	func testBordaSoNoPrimeiroPassoDoQuadro()
	{
		let (engine, cena) = makeEngine()
		engine.input.onKeyDown(.buttonA)

		//Um quadro de 1/20 s = 3 passos: o tiro conta uma vez
		engine.tick(1.0 / 20.0)
		XCTAssertEqual(cena.tiros, 1)
		XCTAssertTrue(engine.snapshot.isDown(.buttonA), "seguido continua pressionado")
		XCTAssertFalse(engine.snapshot.wasPressed(.buttonA))

		engine.tick(1.0 / 60.0)
		XCTAssertEqual(cena.tiros, 1)

		engine.input.onKeyUp(.buttonA)
		engine.input.onKeyDown(.buttonA)
		engine.tick(1.0 / 60.0)
		XCTAssertEqual(cena.tiros, 2)
	}

	func testTeclaPressionadaESoltaNoMesmoQuadroConta()
	{
		let (engine, cena) = makeEngine()
		engine.input.onKeyDown(.buttonA)
		engine.input.onKeyUp(.buttonA)
		engine.tick(1.0 / 60.0)
		XCTAssertEqual(cena.tiros, 1)
		XCTAssertTrue(engine.snapshot.wasReleased(.buttonA))
		XCTAssertFalse(engine.snapshot.isDown(.buttonA))
	}

	func testQuadroSemPassoGuardaABordaParaOProximo()
	{
		let (engine, cena) = makeEngine()
		engine.input.onKeyDown(.buttonA)
		engine.tick(1.0 / 240.0)   //sem passo
		XCTAssertEqual(cena.tiros, 0)
		engine.tick(1.0 / 60.0)
		XCTAssertEqual(cena.tiros, 1)
	}

	func testTeclaSeguradaAoEntrarNaCenaNaoDispara()
	{
		let (engine, cena) = makeEngine()
		let outra = CenaEntrada()
		engine.scenes.registerInstance("b", outra)

		engine.input.onKeyDown(.buttonA)
		engine.tick(1.0 / 60.0)
		XCTAssertEqual(cena.tiros, 1)

		engine.scenes.switchTo("b")
		engine.tick(1.0 / 60.0)
		engine.tick(1.0 / 60.0)
		XCTAssertEqual(outra.tiros, 0, "o A seguido do menu nao atira no jogo")
		XCTAssertFalse(engine.snapshot.isDown(.buttonA))

		engine.input.onKeyUp(.buttonA)
		engine.input.onKeyDown(.buttonA)
		engine.tick(1.0 / 60.0)
		XCTAssertEqual(outra.tiros, 1, "solta e aperta de novo: vale")
	}

	// ---- mapa ----------------------------------------------------------------------

	func testMapaPadraoCombinaTeclasEEixos()
	{
		let (engine, cena) = makeEngine()
		engine.inputMap.bindTilt()

		engine.input.onKeyDown(.dpadRight)
		engine.tick(1.0 / 60.0)
		XCTAssertEqual(cena.horizontais.last ?? 0, 1)

		engine.input.onKeyUp(.dpadRight)
		engine.input.onAxis(.leftX, -0.3)
		engine.tick(1.0 / 60.0)
		XCTAssertEqual(cena.horizontais.last ?? 0, -0.3, accuracy: 1e-9, "stick analogico")
		XCTAssertFalse(engine.inputMap.isDown(.moveLeft, engine.snapshot), "abaixo do limiar nao e 'pressionado'")

		engine.input.onAxis(.leftX, 0)
		engine.input.onAxis(.tiltX, 0.8)
		engine.tick(1.0 / 60.0)
		XCTAssertEqual(cena.horizontais.last ?? 0, 0.8, accuracy: 1e-9, "inclinacao")
		XCTAssertTrue(engine.inputMap.isDown(.moveRight, engine.snapshot))
	}

	func testFireVemDeBotaoVirtualOuGatilho()
	{
		let map = SGInputMap.standard()
		let s1 = SGInputSnapshot(down: [.virtual1], justPressed: [.virtual1], justReleased: [], axes: [:], pointer: SGPointerState())
		XCTAssertTrue(map.justPressed(.fire, s1))
		let s2 = SGInputSnapshot(down: [.rightTrigger], justPressed: [], justReleased: [], axes: [:], pointer: SGPointerState())
		XCTAssertTrue(map.isDown(.fire, s2))
		XCTAssertFalse(map.justPressed(.fire, s2))
	}

	// ---- acao "voltar" ---------------------------------------------------------------

	func testBotaoBChamaOnBackEDesempilha()
	{
		let (engine, cena) = makeEngine()
		let outra = CenaEntrada()
		engine.scenes.registerInstance("b", outra)
		engine.scenes.push("b")
		engine.tick(1.0 / 60.0)
		XCTAssertTrue(engine.currentLevel === outra)

		engine.input.onKeyDown(.buttonB)
		engine.tick(1.0 / 60.0)
		XCTAssertEqual(outra.backs, 1)
		XCTAssertTrue(engine.currentLevel === cena, "nao consumiu: desempilhou")

		cena.consomeBack = true
		engine.input.onKeyUp(.buttonB)
		engine.input.onKeyDown(.buttonB)
		engine.tick(1.0 / 60.0)
		XCTAssertEqual(cena.backs, 1)
		XCTAssertTrue(engine.currentLevel === cena)
	}

	// ---- grupo de foco -----------------------------------------------------------------

	private final class Item: SGFocusable
	{
		let box: CGRect
		init(_ box: CGRect) { self.box = box }
		func contains(_ point: SGVector2D) -> Bool { return box.contains(point.cgPoint) }
	}

	func testFocoAndaComRepeticaoEAtiva()
	{
		let items = [Item(CGRect(x: 0, y: 0, width: 100, height: 50)),
		             Item(CGRect(x: 0, y: 100, width: 100, height: 50)),
		             Item(CGRect(x: 0, y: 200, width: 100, height: 50))]
		let group = SGFocusGroup(items)
		var ativados: [Int] = []
		group.onActivate = { ativados.append($0) }
		let map = SGInputMap.standard()

		func snap(_ down: Set<SGInputKey>, pressed: Set<SGInputKey> = [], pointer: SGPointerState = SGPointerState()) -> SGInputSnapshot
		{
			return SGInputSnapshot(down: down, justPressed: pressed, justReleased: [], axes: [:], pointer: pointer)
		}

		group.update(map, snap([.dpadDown]), 1.0 / 60.0)
		XCTAssertEqual(group.focusedIndex, 1, "primeiro toque: anda um")
		group.update(map, snap([.dpadDown]), 0.2)
		XCTAssertEqual(group.focusedIndex, 1, "antes do atraso nao repete")
		group.update(map, snap([.dpadDown]), 0.25)
		XCTAssertEqual(group.focusedIndex, 2, "repetiu apos 0.4 s")
		group.update(map, snap([.dpadDown]), 0.15)
		XCTAssertEqual(group.focusedIndex, 0, "repete a cada 0.15 s e da a volta")

		group.update(map, snap([], pressed: [.buttonA]), 1.0 / 60.0)
		XCTAssertEqual(ativados, [0])

		//O ponteiro que MOVE sobre o segundo item foca; pressionar so marca e
		//SOLTAR sobre o mesmo item ativa (botao de toque)
		var p = SGPointerState()
		p.position = SGVector2D(10, 120)
		group.update(map, snap([], pointer: p), 1.0 / 60.0)
		XCTAssertEqual(group.focusedIndex, 1)
		p.justPressed = true
		p.isDown = true
		group.update(map, snap([], pointer: p), 1.0 / 60.0)
		XCTAssertEqual(ativados, [0], "pressionar nao ativa")
		p.justPressed = false
		p.isDown = false
		p.justReleased = true
		group.update(map, snap([], pointer: p), 1.0 / 60.0)
		XCTAssertEqual(ativados, [0, 1], "soltar sobre o item ativa")

		//Pressionar num item e soltar noutro nao ativa nenhum
		p = SGPointerState()
		p.position = SGVector2D(10, 220)
		p.isDown = true
		p.justPressed = true
		group.update(map, snap([], pointer: p), 1.0 / 60.0)
		p = SGPointerState()
		p.position = SGVector2D(10, 20)
		p.justReleased = true
		group.update(map, snap([], pointer: p), 1.0 / 60.0)
		XCTAssertEqual(ativados, [0, 1])
		XCTAssertEqual(group.focusedIndex, 0, "o foco seguiu o dedo mesmo assim")
	}

	// ---- inclinacao e sacudida ---------------------------------------------------------

	func testTiltZonaMortaSensibilidadeECalibracao()
	{
		let accel = SGAccelerometer()
		let tilt = SGTilt(accelerometer: accel)
		let input = SGInputState()

		accel.update(0, 0.02, -1)   //quase parado
		tilt.poll(into: input)
		XCTAssertEqual(tilt.value.x, 0, "zona morta")

		accel.update(0, -0.3, -1)   //inclina: y do aparelho = x da tela, sinal -1
		tilt.poll(into: input)
		XCTAssertEqual(tilt.value.x, (0.3 - 0.05) * 2, accuracy: 1e-9)
		input.beginFrame()
		XCTAssertEqual(input.snapshot.axis(.tiltX), (0.3 - 0.05) * 2, accuracy: 1e-9)
		XCTAssertTrue(input.capabilities.hasTilt)

		accel.update(0, -0.9, -1)
		tilt.poll(into: input)
		XCTAssertEqual(tilt.value.x, 1, "satura em 1")

		//Calibrar torna a posicao atual o "parado"
		tilt.calibrate()
		tilt.poll(into: input)
		XCTAssertEqual(tilt.value.x, 0, accuracy: 1e-9)
	}

	func testShakeDetectorDisparaComCooldown()
	{
		let accel = SGAccelerometer()
		let shake = SGShakeDetector(accelerometer: accel)
		accel.update(0, 0, -1)
		shake.update(1.0 / 60.0)   //estimativa inicial da gravidade
		for _ in 0 ..< 10 { shake.update(1.0 / 60.0) }
		XCTAssertEqual(shake.shakeCount, 0)

		accel.update(2.5, 0, -1)
		XCTAssertTrue(shake.update(1.0 / 60.0))
		XCTAssertFalse(shake.update(1.0 / 60.0), "dentro do cooldown")
		XCTAssertEqual(shake.shakeCount, 1)

		accel.update(0, 0, -1)
		for _ in 0 ..< 40 { shake.update(1.0 / 60.0) }
		accel.update(0, 2.5, -1)
		XCTAssertTrue(shake.update(1.0 / 60.0))
		XCTAssertEqual(shake.shakeCount, 2)
	}

	// ---- controles virtuais -------------------------------------------------------------

	func testStickVirtualReivindicaODedoEEscreveOsEixos()
	{
		let touch = SGTouchScreen()
		let input = SGInputState()
		let stick = SGVirtualStick(radius: 100)
		stick.position = SGVector2D(200, 800)

		//Um dedo fora da base nao conta
		touch.onTouchBegan(id: 1, 900, 800)
		stick.update(touch, input)
		XCTAssertFalse(stick.isActive)

		//Um dedo dentro da base e arrastado para a direita alem do raio
		touch.onTouchBegan(id: 2, 210, 800)
		touch.onTouchMoved(id: 2, 450, 800)
		stick.update(touch, input)
		XCTAssertTrue(stick.isActive)
		XCTAssertEqual(stick.value.x, 1, accuracy: 1e-9, "limitado ao raio")
		input.beginFrame()
		XCTAssertEqual(input.snapshot.axis(.leftX), 1, accuracy: 1e-9)

		touch.onTouchEnded(id: 2)
		stick.update(touch, input)
		XCTAssertFalse(stick.isActive)
		XCTAssertEqual(stick.value, .zero)
	}

	func testBotaoVirtualPressionaATecla()
	{
		let touch = SGTouchScreen()
		let input = SGInputState()
		let button = SGVirtualButton(radius: 50, key: .virtual1)
		button.position = SGVector2D(1700, 900)

		touch.onTouchBegan(id: 7, 1710, 890)
		button.update(touch, input)
		input.beginFrame()
		XCTAssertTrue(button.isPressed)
		XCTAssertTrue(input.snapshot.wasPressed(.virtual1))

		touch.onTouchEnded(id: 7)
		button.update(touch, input)
		input.beginFrame()
		XCTAssertTrue(input.snapshot.wasReleased(.virtual1))
	}

	func testPonteiroDoSnapshotVemDoPrimeiroDedo()
	{
		let (engine, _) = makeEngine()
		engine.touchScreen.onTouchDown(100, 200)
		engine.tick(1.0 / 60.0)
		XCTAssertTrue(engine.snapshot.pointer.isDown)
		XCTAssertTrue(engine.snapshot.pointer.justPressed)
		XCTAssertEqual(engine.snapshot.pointer.position, SGVector2D(100, 200))
		engine.tick(1.0 / 60.0)
		XCTAssertFalse(engine.snapshot.pointer.justPressed)
		engine.touchScreen.onTouchUp()
		engine.tick(1.0 / 60.0)
		XCTAssertTrue(engine.snapshot.pointer.justReleased)
	}
}

//Testes do laco de passo fixo, do agendador e do motor dirigido por tick():
//a logica anda o mesmo numero de passos por segundo a 30, 60 ou 120 Hz, um
//toque e visto exatamente uma vez, e a troca de cena interrompe o quadro.

import XCTest
@testable import SGames2D

//Cena de teste: conta passos, move um sprite e ve toques
private final class CenaContadora: SGLevel
{
	var passos = 0
	var toquesVistos = 0
	var posicaoX = 0.0
	var trocarPara: Int?

	override func execute()
	{
		passos += 1
		posicaoX += 5
		if gameManager?.touchScreen.tapped() == true { toquesVistos += 1 }
		if let destino = trocarPara
		{
			trocarPara = nil
			gameManager?.setCurrentLevel(destino)
		}
	}
}

final class LoopTests: XCTestCase
{
	override func tearDown()
	{
		SGTimeManager.restart()
	}

	// ---- SGGameLoop ----------------------------------------------------------

	func testAcumuladorGeraPassosInteirosEGuardaOResto()
	{
		let loop = SGGameLoop(fixedDeltaTime: 0.01)
		var count = 0

		XCTAssertEqual(loop.advance(0.025) { count += 1; return true }, 2)
		XCTAssertEqual(count, 2)
		XCTAssertEqual(loop.accumulator, 0.005, accuracy: 1e-9)
		XCTAssertEqual(loop.alpha, 0.5, accuracy: 1e-9)

		XCTAssertEqual(loop.advance(0.004) { count += 1; return true }, 0, "0.009 < 0.01: nenhum passo")
		XCTAssertEqual(loop.advance(0.001) { count += 1; return true }, 1)
		XCTAssertEqual(count, 3)
	}

	func testTetoDePassosDescartaOExcedente()
	{
		let loop = SGGameLoop(fixedDeltaTime: 0.01)
		loop.maxUpdatesPerFrame = 3

		XCTAssertEqual(loop.advance(1.0) { true }, 3, "um segundo parado nao vira 100 passos")
		XCTAssertEqual(loop.accumulator, 0, "o resto e descartado, nao acumulado")
	}

	func testPassoQueDevolveFalsoEncerraOQuadro()
	{
		let loop = SGGameLoop(fixedDeltaTime: 0.01)
		var count = 0

		let steps = loop.advance(0.05) { count += 1; return count < 2 }
		XCTAssertEqual(steps, 2)
		XCTAssertEqual(loop.accumulator, 0, "o tempo restante do quadro e descartado")
	}

	func testMudarOPassoZeraOAcumulador()
	{
		let loop = SGGameLoop(fixedDeltaTime: 0.01)
		loop.advance(0.005) { true }
		XCTAssertGreaterThan(loop.accumulator, 0)
		loop.fixedDeltaTime = 0.02
		XCTAssertEqual(loop.accumulator, 0)
	}

	// ---- SGEngine.tick -------------------------------------------------------

	//Motor headless a 60 passos/s com duas cenas contadoras
	private struct Rig
	{
		let engine: SGEngine
		let cenaA: CenaContadora
		let cenaB: CenaContadora
	}

	private func makeRig() -> Rig
	{
		let engine = SGEngine(width: 320, height: 240, offscreen: true)
		engine.clock = SGManualClock()
		engine.fixedDeltaTime = 1.0 / 60.0
		engine.interpolatesFrames = false   //desenha so quando a logica anda
		let cenaA = CenaContadora()
		let cenaB = CenaContadora()
		engine.addLevel(cenaA)
		engine.addLevel(cenaB)
		engine.start(at: 0)
		return Rig(engine: engine, cenaA: cenaA, cenaB: cenaB)
	}

	//Um segundo de jogo a 30, 60 e 120 Hz de tela: os mesmos 60 passos
	func testMesmaDistanciaEmQualquerTaxaDeQuadros()
	{
		for hz in [30.0, 60.0, 120.0]
		{
			let rig = makeRig()
			let engine = rig.engine
			let cena = rig.cenaA
			let frames = Int(hz)
			for _ in 0 ..< frames
			{
				engine.tick(1.0 / hz)
			}

			XCTAssertEqual(cena.passos, 60, "\(Int(hz)) Hz: 60 passos por segundo")
			XCTAssertEqual(cena.posicaoX, 300, accuracy: 1e-6, "\(Int(hz)) Hz: 60 * 5 px")
		}
	}

	//A 120 Hz metade dos quadros nao tem passo: o toque espera o proximo que
	//tem. A 30 Hz cada quadro tem dois passos: o toque so aparece no primeiro.
	func testToqueEVistoExatamenteUmaVezEmQualquerTaxa()
	{
		for hz in [30.0, 60.0, 120.0]
		{
			let rig = makeRig()
			let engine = rig.engine
			let cena = rig.cenaA
			engine.touchScreen.onTap(10, 10)

			for _ in 0 ..< 8
			{
				engine.tick(1.0 / hz)
			}

			XCTAssertEqual(cena.toquesVistos, 1, "\(Int(hz)) Hz")
			XCTAssertGreaterThan(cena.passos, 1)
		}
	}

	func testQuadroSemPassoNaoDesenha()
	{
		let engine = makeRig().engine
		XCTAssertEqual(engine.tick(1.0 / 120.0), 0)
		XCTAssertNil(engine.windowManager?.currentImage(), "nada desenhado ainda")
		XCTAssertEqual(engine.tick(1.0 / 120.0), 1)
		XCTAssertNotNil(engine.windowManager?.currentImage())
	}

	func testTrocaDeCenaAconteceNoInicioDoQuadroSeguinte()
	{
		let rig = makeRig()
		let engine = rig.engine
		let cenaA = rig.cenaA
		let cenaB = rig.cenaB
		cenaA.trocarPara = 1

		//Um quadro de 1/20 s = 3 passos; o pedido e no primeiro, mas a cena
		//que pediu termina o quadro e e desenhada; a nova nasce no proximo
		let steps = engine.tick(1.0 / 20.0)
		XCTAssertEqual(steps, 3)
		XCTAssertTrue(engine.currentLevel === cenaA)
		XCTAssertEqual(cenaB.passos, 0, "a cena nova so roda no proximo quadro")
		XCTAssertNotNil(engine.windowManager?.currentImage())

		engine.tick(1.0 / 60.0)
		XCTAssertTrue(engine.currentLevel === cenaB)
		XCTAssertEqual(cenaB.passos, 1)
	}

	func testSaltoDeTempoELimitado()
	{
		let rig = makeRig()
			let engine = rig.engine
			let cena = rig.cenaA
		engine.tick(10)   //dez segundos parado no depurador
		XCTAssertEqual(cena.passos, engine.loop.maxUpdatesPerFrame)
	}

	func testPausaIgnoraTicksEDescartaToques()
	{
		let rig = makeRig()
			let engine = rig.engine
			let cena = rig.cenaA
		engine.pause()
		engine.touchScreen.onTap(1, 1)
		XCTAssertEqual(engine.tick(1.0), 0)
		XCTAssertEqual(cena.passos, 0)

		engine.resume()
		engine.tick(1.0 / 60.0)
		XCTAssertEqual(cena.passos, 1)
		XCTAssertEqual(cena.toquesVistos, 0, "toque feito na pausa nao dispara")
	}

	func testTempoDeJogoAvancaPorPasso()
	{
		let engine = makeRig().engine
		engine.tick(0.5)   //5 passos (teto), nao 30
		XCTAssertEqual(SGTimeManager.stepCount, 5)
		XCTAssertEqual(SGTimeManager.elapsed, 5.0 / 60.0, accuracy: 1e-9)
		XCTAssertEqual(SGTimeManager.getCurrentFrameMilliseconds(), 1000.0 / 60.0, accuracy: 1e-9)
	}

	// ---- SGScheduler ---------------------------------------------------------

	func testAfterDisparaUmaVez()
	{
		let scheduler = SGScheduler()
		var fired = 0
		scheduler.after(0.1) { fired += 1 }

		scheduler.update(0.05)
		XCTAssertEqual(fired, 0)
		scheduler.update(0.05)
		XCTAssertEqual(fired, 1)
		scheduler.update(1.0)
		XCTAssertEqual(fired, 1)
		XCTAssertEqual(scheduler.count, 0)
	}

	func testEveryRepeteERecuperaAtraso()
	{
		let scheduler = SGScheduler()
		var fired = 0
		scheduler.every(0.1) { fired += 1 }

		scheduler.update(0.1)
		XCTAssertEqual(fired, 1)
		scheduler.update(0.35)
		XCTAssertEqual(fired, 4, "0.45 s = 4 disparos; sobra 0.05")
		scheduler.update(0.05)
		XCTAssertEqual(fired, 5)
	}

	func testCancelarDeDentroDoCallbackParaMesmoRecuperandoAtraso()
	{
		let scheduler = SGScheduler()
		var fired = 0
		var task: SGScheduledTask?
		task = scheduler.every(0.1)
		{
			fired += 1
			task?.cancel()
		}

		scheduler.update(1.0)
		XCTAssertEqual(fired, 1)
		XCTAssertEqual(scheduler.count, 0)
	}

	func testCenaLimpaOAgendadorAoSerLiberada()
	{
		let level = SGLevel()
		level.scheduler.every(1) {}
		XCTAssertEqual(level.scheduler.count, 1)
		level.free()
		XCTAssertEqual(level.scheduler.count, 0)
	}
}

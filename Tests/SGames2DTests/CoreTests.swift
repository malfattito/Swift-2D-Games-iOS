//Testes unitarios do nucleo: vetor, temporizador, animacao e wrap de camada.
//O relogio e fixado por SGTimeManager.setCurrentFrameTime, entao os testes
//nao dependem do tempo real.

import XCTest
@testable import SGames2D

final class CoreTests: XCTestCase
{
	override func tearDown()
	{
		SGTimeManager.restart()
	}

	// ---- SGVector2D ----------------------------------------------------------

	func testVetorEValorNaoReferencia()
	{
		var a = SGVector2D(1, 2)
		let b = a
		a.setXY(10, 20)

		XCTAssertEqual(a.getX(), 10)
		XCTAssertEqual(b.getX(), 1, "atribuir copia; b nao muda com a")
	}

	func testVetorFloored()
	{
		let v = SGVector2D(1.9, -0.1).floored()
		XCTAssertEqual(v.x, 1)
		XCTAssertEqual(v.y, -1)
	}

	// ---- SGTimer -------------------------------------------------------------

	func testTimerContaComODtDoQuadro()
	{
		let timer = SGTimer(100)
		SGTimeManager.setCurrentFrameTime(40)

		timer.update()
		XCTAssertFalse(timer.isTimeEnded())
		timer.update()
		XCTAssertFalse(timer.isTimeEnded())
		timer.update()
		XCTAssertTrue(timer.isTimeEnded(), "40+40+40 >= 100")
		XCTAssertEqual(timer.getCurrentTime(), 120)
	}

	func testTimerConsumePreservaOExcedente()
	{
		let timer = SGTimer(100)
		SGTimeManager.setCurrentFrameTime(130)
		timer.update()

		timer.consume()
		XCTAssertEqual(timer.getCurrentTime(), 30, "desconta o intervalo, nao zera")

		timer.restart(50)
		XCTAssertEqual(timer.getCurrentTime(), 0)
		XCTAssertEqual(timer.getEndTime(), 50)
	}

	// ---- SGAnimation ---------------------------------------------------------

	func testAnimacaoAvancaPeloTempoEmLoop()
	{
		let animation = SGAnimation([3, 4, 5])
		animation.setFPS(10)   //100 ms por quadro
		SGTimeManager.setCurrentFrameTime(100)

		XCTAssertEqual(animation.getCurrentFrameIndex(), 3)
		animation.update()
		XCTAssertEqual(animation.getCurrentFrameIndex(), 4)
		animation.update()
		XCTAssertEqual(animation.getCurrentFrameIndex(), 5)
		animation.update()
		XCTAssertEqual(animation.getCurrentFrameIndex(), 3, "loop volta ao primeiro")
		XCTAssertFalse(animation.isEnded())
	}

	func testAnimacaoRapidaAvancaVariosQuadrosNumUpdate()
	{
		let animation = SGAnimation([0, 1, 2, 3])
		animation.setFPS(100)   //10 ms por quadro
		SGTimeManager.setCurrentFrameTime(35)

		animation.update()
		XCTAssertEqual(animation.getCurrentFrameIndex(), 3, "35 ms = 3 quadros de 10 ms, sobra 5")
	}

	func testAnimacaoSemLoopTermina()
	{
		let animation = SGAnimation([7, 8])
		animation.setLoop(false)
		animation.setFPS(10)
		SGTimeManager.setCurrentFrameTime(100)

		animation.update()
		XCTAssertEqual(animation.getCurrentFrameIndex(), 8)
		XCTAssertFalse(animation.isEnded())
		animation.update()
		XCTAssertTrue(animation.isEnded())
		XCTAssertEqual(animation.getCurrentFrameIndex(), 8, "parada no ultimo quadro")

		animation.restart()
		XCTAssertFalse(animation.isEnded())
		XCTAssertEqual(animation.getCurrentFrameIndex(), 7)
	}

	// ---- SGTileMap.wrapIndex ---------------------------------------------------

	func testWrapRepeteOMapaNosDoisSentidos()
	{
		XCTAssertEqual(SGTileMap.wrapIndex(0, 10), 0)
		XCTAssertEqual(SGTileMap.wrapIndex(10, 10), 0)
		XCTAssertEqual(SGTileMap.wrapIndex(13, 10), 3)
		XCTAssertEqual(SGTileMap.wrapIndex(-1, 10), 9)
		XCTAssertEqual(SGTileMap.wrapIndex(-10, 10), 0)
		XCTAssertEqual(SGTileMap.wrapIndex(-13, 10), 7)
	}

	// ---- sensores como portadores de valor -----------------------------------

	func testSensoresSemDriverLeemZeroEAceitamEscrita()
	{
		let accel = SGAccelerometer()
		XCTAssertEqual(accel.getX(), 0)
		accel.update(0.1, -0.5, 0.9)
		XCTAssertEqual(accel.getY(), -0.5)
		accel.reset()
		XCTAssertEqual(accel.getZ(), 0)
	}
}

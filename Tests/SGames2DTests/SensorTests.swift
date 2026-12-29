//O contrato dos sensores: ligar, permissao negada, leituras congeladas por
//quadro, segundo plano, e as contas de atitude e bussola conferidas contra
//giros feitos a mao.

import XCTest
@testable import SGames2D
import SGames2DTesting

final class SensorTests: XCTestCase
{
	override func tearDown()
	{
		SGTimeManager.restart()
	}

	private func engine(_ fake: SGFakeSensors) -> SGEngine
	{
		let engine = SGEngine(width: 320, height: 180, offscreen: true,
		                      services: SGEngineServices(storage: SGMemoryKeyValueStore(), sensors: fake))
		engine.addLevel(SGLevel())
		engine.start()
		return engine
	}

	func testLeiturasCongelamPorQuadro()
	{
		let fake = SGFakeSensors([.gyroscope])
		let engine = self.engine(fake)
		fake.emit(.gyroscope, [9, 9, 9])
		engine.sensors.enable(.gyroscope, rate: .ui)
		XCTAssertEqual(fake.rates[.gyroscope]?.interval, 1.0 / 30)

		fake.emit(.gyroscope, [1, 2, 3])
		XCTAssertNil(engine.sensors.latest(.gyroscope), "so no quadro seguinte")
		engine.tick(1.0 / 60)
		XCTAssertEqual(engine.sensors.vector(.gyroscope), SGVector3(1, 2, 3))
		fake.emit(.gyroscope, [4, 5, 6])
		XCTAssertEqual(engine.sensors.vector(.gyroscope), SGVector3(1, 2, 3), "o quadro inteiro ve o mesmo valor")
		engine.tick(1.0 / 60)
		XCTAssertEqual(engine.sensors.scalar(.gyroscope), 4)
		engine.sensors.disable(.gyroscope)
		XCTAssertNil(engine.sensors.latest(.gyroscope))
		XCTAssertTrue(fake.rates.isEmpty)
	}

	func testSensorAusenteOuNegadoNaoQuebra()
	{
		let fake = SGFakeSensors([.stepCounter])
		let engine = self.engine(fake)
		var answers: [SGSensorPermission] = []
		engine.sensors.enable(.pressure) { answers.append($0) }
		fake.permission = .denied
		engine.sensors.enable(.stepCounter) { answers.append($0) }
		XCTAssertEqual(answers, [.unavailable, .denied])
		XCTAssertTrue(engine.sensors.enabled.isEmpty)
		XCTAssertEqual(engine.sensors.scalar(.pressure, fallback: 1013), 1013)
		XCTAssertNil(engine.sensors.heading)
	}

	func testSegundoPlanoDesligaEVolta()
	{
		let fake = SGFakeSensors([.gravity])
		let engine = self.engine(fake)
		engine.sensors.enable(.gravity)
		engine.pause()
		XCTAssertTrue(fake.rates.isEmpty)
		engine.resume()
		XCTAssertNotNil(fake.rates[.gravity])
		engine.finish()
		XCTAssertTrue(fake.rates.isEmpty)
	}

	func testAtitudeEBussolaConcordam()
	{
		//O aparelho deitado, com o topo apontando para `heading` graus: o norte
		//aparece girado para o outro lado nos eixos dele
		for heading in stride(from: 5.0, to: 360, by: 25)
		{
			let a = heading * .pi / 180
			let north = SGVector3(-sin(a), cos(a), 0)
			let up = SGVector3(0, 0, 1)
			let attitude = SGSensorMath.attitude(fromQuaternion: SGSensorMath.quaternion(north: north, up: up))
			XCTAssertEqual(attitude.headingDegrees, heading, accuracy: 1e-6)
			XCTAssertEqual(attitude.pitch, 0, accuracy: 1e-9)
			XCTAssertEqual(attitude.roll, 0, accuracy: 1e-9)
			//O campo magnetico mergulha para o chao; so a parte deitada conta
			XCTAssertEqual(SGSensorMath.heading(magnetic: north * 20 - up * 40, gravity: up * 9.8), heading, accuracy: 1e-6)
		}
	}

	func testInclinarOTopoParaCimaDaPitchPositivo()
	{
		//Topo levantado 30 graus, olhando para o norte
		let a = Double.pi / 6
		let up = SGVector3(0, sin(a), cos(a)), north = SGVector3(0, cos(a), -sin(a))
		let attitude = SGSensorMath.attitude(fromQuaternion: SGSensorMath.quaternion(north: north, up: up))
		XCTAssertEqual(attitude.pitch, a, accuracy: 1e-9)
		XCTAssertEqual(attitude.headingDegrees.truncatingRemainder(dividingBy: 360), 0, accuracy: 1e-6)
	}

	func testQuaternioGiraOAparelhoParaOMundo()
	{
		func rotate(_ v: SGVector3, _ q: [Double]) -> SGVector3
		{
			let u = SGVector3(q[0], q[1], q[2])
			return v + u.cross(u.cross(v) + v * q[3]) * 2
		}

		var random = SystemRandomNumberGenerator()
		for _ in 0 ..< 200
		{
			func axis() -> SGVector3
			{
				return SGVector3(.random(in: -1 ... 1, using: &random), .random(in: -1 ... 1, using: &random), .random(in: -1 ... 1, using: &random))
			}
			let up = axis().normalized
			let side = axis()
			let north = (side - up * side.dot(up)).normalized
			let q = SGSensorMath.quaternion(north: north, up: up)
			XCTAssertLessThan((rotate(up, q) - SGVector3(0, 0, 1)).length, 1e-6)
			XCTAssertLessThan((rotate(north, q) - SGVector3(0, 1, 0)).length, 1e-6)
		}
	}
}

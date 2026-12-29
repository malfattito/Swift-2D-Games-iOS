/***********************************************************************
*Name: SGSensorService / SGSensorState
*Description: the contract between the engine and the device sensors, the
*             same the Dart engine has: a scene asks what exists, enables
*             what it wants and reads values frozen once per frame. The host
*             supplies the service (SGCoreMotionSensors on iOS); elsewhere,
*             and in tests, SGNoopSensors or a fake. Units and axes follow
*             Android: m/s2 with the reaction of gravity (a device lying
*             face up reads +9.8 on z), rad/s, microtesla, hPa. The tilt and
*             shake helpers of the games stay in SGTilt.swift.
*Author: Silvano Malfatti
************************************************************************/

import Foundation

public enum SGSensorKind: String, CaseIterable
{
	//Aceleracao com a gravidade, so a gravidade, e sem ela: m/s2
	case accelerometer, gravity, linearAcceleration
	//rad/s em torno dos eixos do aparelho
	case gyroscope
	//Quaternio [x, y, z, w] do aparelho para o mundo (leste, norte, cima); o
	//de jogo nao usa a bussola: gira macio, mas o norte dele e arbitrario
	case rotationVector, gameRotationVector
	//microtesla
	case magneticField
	//hPa
	case pressure
	//Passos desde que foi ligado
	case stepCounter
	//[nivel 0..1, carregando 0|1]
	case battery
}

public enum SGSensorRate
{
	case slow, normal, ui, game, fastest

	//Segundos entre duas leituras
	public var interval: TimeInterval
	{
		switch self
		{
		case .slow: return 0.2
		case .normal: return 1.0 / 15
		case .ui: return 1.0 / 30
		case .game: return 0.02
		case .fastest: return 0.01
		}
	}
}

public enum SGSensorPermission
{
	case granted, denied, unavailable
}

public enum SGSensorAccuracy: Int
{
	case unknown, unreliable, low, medium, high
}

public struct SGSensorInfo: Equatable
{
	public let kind: SGSensorKind
	public let name: String
	public let requiresPermission: Bool

	public init(kind: SGSensorKind, name: String, requiresPermission: Bool = false)
	{
		self.kind = kind
		self.name = name
		self.requiresPermission = requiresPermission
	}
}

public struct SGSensorReading
{
	public let kind: SGSensorKind
	public let values: [Double]
	//Segundos num relogio que so anda para a frente
	public let timestamp: TimeInterval
	public let accuracy: SGSensorAccuracy

	public init(_ kind: SGSensorKind, _ values: [Double], timestamp: TimeInterval, accuracy: SGSensorAccuracy = .unknown)
	{
		self.kind = kind
		self.values = values
		self.timestamp = timestamp
		self.accuracy = accuracy
	}

	public init(_ kind: SGSensorKind, _ v: SGVector3, timestamp: TimeInterval, accuracy: SGSensorAccuracy = .unknown)
	{
		self.init(kind, [v.x, v.y, v.z], timestamp: timestamp, accuracy: accuracy)
	}

	public var scalar: Double { return values.first ?? 0 }

	public var vector: SGVector3
	{
		return SGVector3(scalar, values.count > 1 ? values[1] : 0, values.count > 2 ? values[2] : 0)
	}
}

//Tudo na thread principal: as chamadas e as leituras
public protocol SGSensorService: AnyObject
{
	var available: [SGSensorInfo] { get }
	func requestPermission(_ kind: SGSensorKind, completion: @escaping (SGSensorPermission) -> Void)
	func start(_ kind: SGSensorKind, rate: SGSensorRate, onReading: @escaping (SGSensorReading) -> Void)
	func stop(_ kind: SGSensorKind)
}

public final class SGNoopSensors: SGSensorService
{
	public init() {}
	public let available: [SGSensorInfo] = []
	public func requestPermission(_ kind: SGSensorKind, completion: @escaping (SGSensorPermission) -> Void) { completion(.unavailable) }
	public func start(_ kind: SGSensorKind, rate: SGSensorRate, onReading: @escaping (SGSensorReading) -> Void) {}
	public func stop(_ kind: SGSensorKind) {}
}

/***********************************************************************
*Name: SGSensorState
*Description: the sensors as a scene sees them (engine.sensors). Readings
*             arrive at any time and are frozen by beginFrame, so every
*             object reads the same value for the whole frame. A sensor stays
*             on until disabled; it is switched off while the app is in the
*             background and comes back with it.
*Author: Silvano Malfatti
************************************************************************/
public final class SGSensorState
{
	private let service: () -> SGSensorService
	private var rates: [SGSensorKind: SGSensorRate] = [:]
	private var incoming: [SGSensorKind: SGSensorReading] = [:]
	private var frozen: [SGSensorKind: SGSensorReading] = [:]
	private var suspended = false

	//Cada leitura na hora em que chega, para quem nao pode perder nenhuma
	public var onReading: ((SGSensorReading) -> Void)?

	init(service: @escaping () -> SGSensorService)
	{
		self.service = service
	}

	public var available: [SGSensorInfo] { return service().available }
	public func has(_ kind: SGSensorKind) -> Bool { return available.contains { $0.kind == kind } }
	public var enabled: Set<SGSensorKind> { return Set(rates.keys) }

	/***********************************************************
	*Name: enable
	*Description: turns a sensor on, asking for permission where it needs one.
	*             With no such sensor the answer is `unavailable` and nothing
	*             breaks: latest() stays nil.
	*Parameters: SGSensorKind, SGSensorRate, ((SGSensorPermission) -> Void)?
	*Return: none
	************************************************************/
	public func enable(_ kind: SGSensorKind, rate: SGSensorRate = .game, completion: ((SGSensorPermission) -> Void)? = nil)
	{
		guard has(kind) else
		{
			completion?(.unavailable)
			return
		}

		rates[kind] = rate
		service().requestPermission(kind)
		{
			[weak self] permission in
			//Pode ter sido desligado enquanto a pessoa respondia
			if let self = self, self.rates[kind] != nil
			{
				if permission == .granted { self.listen(kind) }
				else { self.rates[kind] = nil }
			}
			completion?(permission)
		}
	}

	private func listen(_ kind: SGSensorKind)
	{
		guard !suspended, let rate = rates[kind] else { return }
		service().start(kind, rate: rate)
		{
			[weak self] reading in
			guard let self = self, self.rates[reading.kind] != nil else { return }
			self.incoming[reading.kind] = reading
			self.onReading?(reading)
		}
	}

	public func disable(_ kind: SGSensorKind)
	{
		guard rates.removeValue(forKey: kind) != nil else { return }
		service().stop(kind)
		incoming[kind] = nil
		frozen[kind] = nil
	}

	public func disableAll()
	{
		for kind in enabled { disable(kind) }
	}

	func suspend()
	{
		suspended = true
		for kind in rates.keys { service().stop(kind) }
	}

	func resume()
	{
		suspended = false
		for kind in rates.keys { listen(kind) }
	}

	func beginFrame()
	{
		if incoming.isEmpty { return }
		frozen.merge(incoming) { _, new in new }
		incoming.removeAll(keepingCapacity: true)
	}

	// ---- leitura -----------------------------------------------------------

	public func latest(_ kind: SGSensorKind) -> SGSensorReading? { return frozen[kind] }
	public func vector(_ kind: SGSensorKind) -> SGVector3 { return frozen[kind]?.vector ?? .zero }
	public func scalar(_ kind: SGSensorKind, fallback: Double = 0) -> Double { return frozen[kind]?.scalar ?? fallback }

	public var attitude: SGAttitude?
	{
		guard let reading = frozen[.gameRotationVector] ?? frozen[.rotationVector] else { return nil }
		return SGSensorMath.attitude(fromQuaternion: reading.values)
	}

	//Rumo da bussola, 0 a 360 com 0 no norte magnetico; nil sem bussola
	public var heading: Double?
	{
		if let rotation = frozen[.rotationVector]
		{
			return SGSensorMath.attitude(fromQuaternion: rotation.values).headingDegrees
		}
		guard let magnetic = frozen[.magneticField], let gravity = frozen[.gravity] ?? frozen[.accelerometer] else { return nil }
		return SGSensorMath.heading(magnetic: magnetic.vector, gravity: gravity.vector)
	}
}

// ---- contas -----------------------------------------------------------------

//Radianos: em torno da vertical, do eixo x e do eixo y do aparelho
public struct SGAttitude: Equatable
{
	public let yaw: Double
	public let pitch: Double
	public let roll: Double

	public var headingDegrees: Double { return SGSensorMath.compass(-yaw) }
}

public enum SGSensorMath
{
	public static let gravity = 9.80665

	static func compass(_ radians: Double) -> Double
	{
		let degrees = (radians * 180 / .pi).truncatingRemainder(dividingBy: 360)
		return degrees < 0 ? degrees + 360 : degrees
	}

	public static func attitude(fromQuaternion q: [Double]) -> SGAttitude
	{
		guard q.count >= 4 else { return SGAttitude(yaw: 0, pitch: 0, roll: 0) }
		let (x, y, z, w) = (q[0], q[1], q[2], q[3])
		//Da matriz aparelho -> mundo: o eixo y do aparelho da o rumo, a
		//linha de cima da a inclinacao
		return SGAttitude(yaw: atan2(-2 * (x * y - w * z), w * w - x * x + y * y - z * z),
		                  pitch: asin(min(1, max(-1, 2 * (y * z + w * x)))),
		                  roll: atan2(-2 * (x * z - w * y), w * w - x * x - y * y + z * z))
	}

	/***********************************************************
	*Name: quaternion
	*Description: the device-to-world quaternion [x, y, z, w] from where north
	*             and up point on the device axes. North may lean: only its
	*             horizontal part counts.
	*Parameters: SGVector3, SGVector3
	*Return: [Double]
	************************************************************/
	public static func quaternion(north: SGVector3, up: SGVector3) -> [Double]
	{
		let u = up.normalized
		let e = north.cross(u).normalized
		let n = u.cross(e)
		guard e != .zero else { return [0, 0, 0, 1] }

		//As linhas da matriz sao leste, norte e cima; divide-se pelo maior
		//dos quatro termos, que e o que nao perde precisao
		let trace = e.x + n.y + u.z
		if trace > 0
		{
			let s = 2 * (trace + 1).squareRoot()
			return [(u.y - n.z) / s, (e.z - u.x) / s, (n.x - e.y) / s, s / 4]
		}
		if e.x > n.y && e.x > u.z
		{
			let s = 2 * (1 + e.x - n.y - u.z).squareRoot()
			return [s / 4, (e.y + n.x) / s, (e.z + u.x) / s, (u.y - n.z) / s]
		}
		if n.y > u.z
		{
			let s = 2 * (1 + n.y - e.x - u.z).squareRoot()
			return [(e.y + n.x) / s, s / 4, (n.z + u.y) / s, (e.z - u.x) / s]
		}
		let s = 2 * (1 + u.z - e.x - n.y).squareRoot()
		return [(e.z + u.x) / s, (n.z + u.y) / s, s / 4, (n.x - e.y) / s]
	}

	//Para onde aponta o topo da tela, sem precisar da atitude
	public static func heading(magnetic: SGVector3, gravity: SGVector3) -> Double
	{
		let up = gravity.normalized
		let east = magnetic.cross(up).normalized
		guard east != .zero else { return 0 }
		return compass(atan2(east.y, up.cross(east).y))
	}
}

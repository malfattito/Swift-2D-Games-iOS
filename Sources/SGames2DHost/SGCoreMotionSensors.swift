/***********************************************************************
*Name: SGCoreMotionSensors
*Description: the sensors of an iPhone or iPad behind SGSensorService. One
*             CMDeviceMotion stream answers for acceleration, gravity,
*             gyroscope, attitude and magnetic field; the barometer, the
*             pedometer and the battery have sources of their own. Values
*             leave in Android's units and signs, as the contract asks.
*             The barometer and the pedometer make iOS end the app when its
*             Info.plist has no NSMotionUsageDescription, so without that key
*             they are not offered. Location and heart rate are left out on
*             purpose: a game that links them owes the App Store a reason.
*Author: Silvano Malfatti
************************************************************************/

#if os(iOS)
import CoreMotion
import SGames2D
import UIKit

public final class SGCoreMotionSensors: SGSensorService
{
	private typealias Listener = (rate: SGSensorRate, send: (SGSensorReading) -> Void)

	private static let motionKinds: Set<SGSensorKind> =
		[.accelerometer, .gravity, .linearAcceleration, .gyroscope, .rotationVector, .gameRotationVector, .magneticField]
	private static let compassKinds: Set<SGSensorKind> = [.rotationVector, .magneticField]

	private let motion = CMMotionManager()
	private let altimeter = CMAltimeter()
	private let pedometer = CMPedometer()
	private var listeners: [SGSensorKind: Listener] = [:]
	private var frame: CMAttitudeReferenceFrame?
	private var batteryObservers: [NSObjectProtocol] = []

	public init() {}

	deinit
	{
		for kind in Array(listeners.keys) { stop(kind) }
	}

	private var hasCompass: Bool
	{
		return CMMotionManager.availableAttitudeReferenceFrames().contains(.xMagneticNorthZVertical)
	}

	public private(set) lazy var available: [SGSensorInfo] =
	{
		var found: [SGSensorInfo] = []
		if motion.isDeviceMotionAvailable
		{
			for kind in SGSensorKind.allCases where SGCoreMotionSensors.motionKinds.contains(kind)
			{
				if !SGCoreMotionSensors.compassKinds.contains(kind) || hasCompass
				{
					found.append(SGSensorInfo(kind: kind, name: "CMDeviceMotion"))
				}
			}
		}
		if Bundle.main.object(forInfoDictionaryKey: "NSMotionUsageDescription") != nil
		{
			if CMAltimeter.isRelativeAltitudeAvailable()
			{
				found.append(SGSensorInfo(kind: .pressure, name: "CMAltimeter", requiresPermission: true))
			}
			if CMPedometer.isStepCountingAvailable()
			{
				found.append(SGSensorInfo(kind: .stepCounter, name: "CMPedometer", requiresPermission: true))
			}
		}
		found.append(SGSensorInfo(kind: .battery, name: "UIDevice"))
		return found
	}()

	//O iOS pergunta sozinho no primeiro start; aqui so se sabe de um nao ja dado
	public func requestPermission(_ kind: SGSensorKind, completion: @escaping (SGSensorPermission) -> Void)
	{
		guard let info = available.first(where: { $0.kind == kind }) else { return completion(.unavailable) }
		guard info.requiresPermission else { return completion(.granted) }
		let status = kind == .pressure ? CMAltimeter.authorizationStatus() : CMPedometer.authorizationStatus()
		completion(status == .denied || status == .restricted ? .denied : .granted)
	}

	public func start(_ kind: SGSensorKind, rate: SGSensorRate, onReading: @escaping (SGSensorReading) -> Void)
	{
		listeners[kind] = (rate, onReading)
		switch kind
		{
		case .pressure: startPressure()
		case .stepCounter: startSteps()
		case .battery: startBattery()
		default: updateMotion()
		}
	}

	public func stop(_ kind: SGSensorKind)
	{
		guard listeners.removeValue(forKey: kind) != nil else { return }
		switch kind
		{
		case .pressure: altimeter.stopRelativeAltitudeUpdates()
		case .stepCounter: pedometer.stopUpdates()
		case .battery: stopBattery()
		default: updateMotion()
		}
	}

	private func send(_ kind: SGSensorKind, _ values: [Double], at time: TimeInterval, accuracy: SGSensorAccuracy = .unknown)
	{
		listeners[kind]?.send(SGSensorReading(kind, values, timestamp: time, accuracy: accuracy))
	}

	// ---- movimento -----------------------------------------------------------

	//Um fluxo so para todos: no ritmo do mais rapido, e com a bussola ligada
	//apenas se alguem precisa dela
	private func updateMotion()
	{
		let active = listeners.filter { SGCoreMotionSensors.motionKinds.contains($0.key) }
		guard let interval = active.values.map({ $0.rate.interval }).min() else
		{
			motion.stopDeviceMotionUpdates()
			frame = nil
			return
		}

		motion.deviceMotionUpdateInterval = interval
		let usesCompass = !SGCoreMotionSensors.compassKinds.isDisjoint(with: active.keys)
		let wanted: CMAttitudeReferenceFrame = usesCompass ? .xMagneticNorthZVertical : .xArbitraryZVertical
		if frame == wanted { return }

		motion.stopDeviceMotionUpdates()
		frame = wanted
		motion.startDeviceMotionUpdates(using: wanted, to: .main)
		{
			[weak self] data, _ in
			if let data = data { self?.read(data) }
		}
	}

	private func read(_ data: CMDeviceMotion)
	{
		//A Apple da a gravidade como puxao, em g; o contrato, como reacao, em m/s2
		let g = -SGSensorMath.gravity
		let gravity = SGVector3(data.gravity.x, data.gravity.y, data.gravity.z) * g
		let linear = SGVector3(data.userAcceleration.x, data.userAcceleration.y, data.userAcceleration.z) * g
		let total = gravity + linear
		let time = data.timestamp

		send(.gravity, [gravity.x, gravity.y, gravity.z], at: time)
		send(.linearAcceleration, [linear.x, linear.y, linear.z], at: time)
		send(.accelerometer, [total.x, total.y, total.z], at: time)
		send(.gyroscope, [data.rotationRate.x, data.rotationRate.y, data.rotationRate.z], at: time)

		if listeners[.rotationVector] != nil || listeners[.gameRotationVector] != nil
		{
			//A matriz leva da referencia ao aparelho: a primeira coluna e o x da
			//referencia (o norte, ou um rumo qualquer) nos eixos do aparelho
			let m = data.attitude.rotationMatrix
			let q = SGSensorMath.quaternion(north: SGVector3(m.m11, m.m21, m.m31), up: gravity)
			send(.rotationVector, q, at: time)
			send(.gameRotationVector, q, at: time)
		}

		if listeners[.magneticField] != nil
		{
			let field = data.magneticField.field
			send(.magneticField, [field.x, field.y, field.z], at: time, accuracy: SGCoreMotionSensors.accuracy(data.magneticField.accuracy))
		}
	}

	private static func accuracy(_ value: CMMagneticFieldCalibrationAccuracy) -> SGSensorAccuracy
	{
		switch value
		{
		case .low: return .low
		case .medium: return .medium
		case .high: return .high
		default: return .unreliable
		}
	}

	// ---- os outros --------------------------------------------------------------

	private func startPressure()
	{
		altimeter.startRelativeAltitudeUpdates(to: .main)
		{
			[weak self] data, _ in
			//kPa para hPa
			if let data = data { self?.send(.pressure, [data.pressure.doubleValue * 10], at: data.timestamp) }
		}
	}

	private func startSteps()
	{
		pedometer.startUpdates(from: Date())
		{
			[weak self] data, _ in
			guard let steps = data?.numberOfSteps.doubleValue else { return }
			DispatchQueue.main.async { self?.send(.stepCounter, [steps], at: ProcessInfo.processInfo.systemUptime) }
		}
	}

	private func startBattery()
	{
		UIDevice.current.isBatteryMonitoringEnabled = true
		if batteryObservers.isEmpty
		{
			batteryObservers = [UIDevice.batteryLevelDidChangeNotification, UIDevice.batteryStateDidChangeNotification].map
			{
				NotificationCenter.default.addObserver(forName: $0, object: nil, queue: .main) { [weak self] _ in self?.readBattery() }
			}
		}
		readBattery()
	}

	private func readBattery()
	{
		let device = UIDevice.current
		//-1 e "nao sei" (simulador)
		guard device.batteryLevel >= 0 else { return }
		let charging = device.batteryState == .charging || device.batteryState == .full
		send(.battery, [Double(device.batteryLevel), charging ? 1 : 0], at: ProcessInfo.processInfo.systemUptime)
	}

	private func stopBattery()
	{
		for observer in batteryObservers { NotificationCenter.default.removeObserver(observer) }
		batteryObservers = []
		UIDevice.current.isBatteryMonitoringEnabled = false
	}
}
#endif

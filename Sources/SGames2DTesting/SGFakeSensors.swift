/***********************************************************************
*Name: SGFakeSensors
*Description: sensors driven by hand: a test says what exists and what
*             permission answers, and emits the readings.
*Author: Silvano Malfatti
************************************************************************/

import Foundation
import SGames2D

public final class SGFakeSensors: SGSensorService
{
	public var available: [SGSensorInfo]
	public var permission = SGSensorPermission.granted
	public private(set) var rates: [SGSensorKind: SGSensorRate] = [:]
	private var listeners: [SGSensorKind: (SGSensorReading) -> Void] = [:]

	public init(_ kinds: [SGSensorKind])
	{
		available = kinds.map { SGSensorInfo(kind: $0, name: "fake") }
	}

	public func requestPermission(_ kind: SGSensorKind, completion: @escaping (SGSensorPermission) -> Void)
	{
		completion(permission)
	}

	public func start(_ kind: SGSensorKind, rate: SGSensorRate, onReading: @escaping (SGSensorReading) -> Void)
	{
		rates[kind] = rate
		listeners[kind] = onReading
	}

	public func stop(_ kind: SGSensorKind)
	{
		rates[kind] = nil
		listeners[kind] = nil
	}

	//Quem nao esta ligado nao ouve
	public func emit(_ kind: SGSensorKind, _ values: [Double], at time: TimeInterval = 0)
	{
		listeners[kind]?(SGSensorReading(kind, values, timestamp: time))
	}
}

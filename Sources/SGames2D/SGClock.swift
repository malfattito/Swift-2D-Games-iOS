/***********************************************************************
*Name: SGClock
*Description: a monotonic source of seconds. The engine measures its own work
*             with it and the tests replace it by a manual clock, so nothing
*             in the core reads the wall clock directly.
*Author: Silvano Malfatti
************************************************************************/

import Foundation

public protocol SGClock: AnyObject
{
	//Segundos desde um instante arbitrario, sempre crescendo
	func now() -> TimeInterval
}

public final class SGSystemClock: SGClock
{
	public init() {}

	public func now() -> TimeInterval
	{
		return Double(DispatchTime.now().uptimeNanoseconds) / 1_000_000_000.0
	}
}

//Relogio de teste: so anda quando mandam
public final class SGManualClock: SGClock
{
	public private(set) var time: TimeInterval

	public init(_ start: TimeInterval = 0)
	{
		time = start
	}

	public func now() -> TimeInterval { return time }

	public func advance(by seconds: TimeInterval)
	{
		time += max(0, seconds)
	}
}

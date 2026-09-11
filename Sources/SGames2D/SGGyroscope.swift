/***********************************************************************
*Name: SGGyroscope
*Description: the device rotation rate (rad/s per axis) as the scenes read
*             it. Value holder only: fed by the host's SGMotionDriver, read
*             by the loop thread. Without a driver it reads zero.
*Author: Silvano Malfatti
************************************************************************/

import Foundation

public final class SGGyroscope
{
	private let lock = NSLock()
	private var x = 0.0
	private var y = 0.0
	private var z = 0.0

	public init() {}

	//Escrita pelo host (thread principal)
	public func update(_ x: Double, _ y: Double, _ z: Double)
	{
		lock.lock()
		self.x = x; self.y = y; self.z = z
		lock.unlock()
	}

	public func reset()
	{
		update(0, 0, 0)
	}

	//Leitura pela cena (thread do laco)
	public func getX() -> Double { lock.lock(); defer { lock.unlock() }; return x }
	public func getY() -> Double { lock.lock(); defer { lock.unlock() }; return y }
	public func getZ() -> Double { lock.lock(); defer { lock.unlock() }; return z }
}

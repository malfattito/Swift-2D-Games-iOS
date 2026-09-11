/***********************************************************************
*Name: SGAccelerometer
*Description: the device tilt as the scenes read it (gravity, in g, per axis).
*             This is only the value holder: the host feeds it (on iOS the
*             SGMotionDriver in SGames2DHost, from CoreMotion) and the loop
*             thread reads it, so the core stays free of platform frameworks.
*             Without a driver it reads zero.
*Author: Silvano Malfatti
************************************************************************/

import Foundation

public final class SGAccelerometer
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

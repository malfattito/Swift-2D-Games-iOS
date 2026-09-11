/***********************************************************************
*Name: SGAccelerometer
*Description: the device tilt as the scenes read it (gravity, in g, per axis).
*             This is only the value holder: the host feeds it (on iOS the
*             SGMotionDriver in SGames2DHost, from CoreMotion) and the loop
*             engine reads it on the same (main) thread, so the core stays
*             free of platform frameworks and of locks.
*             Without a driver it reads zero.
*Author: Silvano Malfatti
************************************************************************/

import Foundation

public final class SGAccelerometer
{
	private var x = 0.0
	private var y = 0.0
	private var z = 0.0

	public init() {}

	//Escrita pelo host
	public func update(_ x: Double, _ y: Double, _ z: Double)
	{
		self.x = x; self.y = y; self.z = z
	}

	public func reset()
	{
		update(0, 0, 0)
	}

	//Leitura pela cena
	public func getX() -> Double { return x }
	public func getY() -> Double { return y }
	public func getZ() -> Double { return z }
}

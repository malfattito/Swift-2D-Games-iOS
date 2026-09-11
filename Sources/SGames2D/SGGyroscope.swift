/***********************************************************************
*Name: SGGyroscope
*Description: the device rotation rate (rad/s per axis) as the scenes read
*             it. Value holder only: fed by the host's SGMotionDriver, read
*             by the engine on the same (main) thread. Without a driver it reads zero.
*Author: Silvano Malfatti
************************************************************************/

import Foundation

public final class SGGyroscope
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

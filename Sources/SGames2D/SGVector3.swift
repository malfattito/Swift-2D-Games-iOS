/***********************************************************************
*Name: SGVector3
*Description: three axes of a sensor reading. Only what the sensors need;
*             the game world stays in SGVector2D.
*Author: Silvano Malfatti
************************************************************************/

import Foundation

public struct SGVector3: Equatable
{
	public var x: Double
	public var y: Double
	public var z: Double

	public static let zero = SGVector3(0, 0, 0)

	public init(_ x: Double, _ y: Double, _ z: Double)
	{
		self.x = x
		self.y = y
		self.z = z
	}

	public var length: Double { return dot(self).squareRoot() }

	public var normalized: SGVector3
	{
		let l = length
		return l == 0 ? .zero : self * (1 / l)
	}

	public func dot(_ o: SGVector3) -> Double { return x * o.x + y * o.y + z * o.z }

	public func cross(_ o: SGVector3) -> SGVector3
	{
		return SGVector3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x)
	}

	public static func + (a: SGVector3, b: SGVector3) -> SGVector3 { return SGVector3(a.x + b.x, a.y + b.y, a.z + b.z) }
	public static func - (a: SGVector3, b: SGVector3) -> SGVector3 { return SGVector3(a.x - b.x, a.y - b.y, a.z - b.z) }
	public static func * (a: SGVector3, s: Double) -> SGVector3 { return SGVector3(a.x * s, a.y * s, a.z * s) }
	public static prefix func - (a: SGVector3) -> SGVector3 { return a * -1 }
}

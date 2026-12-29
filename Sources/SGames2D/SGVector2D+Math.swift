/***********************************************************************
*Name: SGVector2D+Math
*Description: the vector algebra the camera and the renderer need
*             (operators, rotation, interpolation), kept apart from the
*             Java-shaped getters of SGVector2D.
*Author: Silvano Malfatti
************************************************************************/

import CoreGraphics
import Foundation

extension SGVector2D: Equatable
{
	public static func == (a: SGVector2D, b: SGVector2D) -> Bool { return a.x == b.x && a.y == b.y }

	public static let zero = SGVector2D(0, 0)
	public static let one = SGVector2D(1, 1)
	public static let half = SGVector2D(0.5, 0.5)

	public init(_ point: CGPoint)
	{
		self.init(Double(point.x), Double(point.y))
	}

	public var cgPoint: CGPoint { return CGPoint(x: x, y: y) }

	public static func + (a: SGVector2D, b: SGVector2D) -> SGVector2D { return SGVector2D(a.x + b.x, a.y + b.y) }
	public static func - (a: SGVector2D, b: SGVector2D) -> SGVector2D { return SGVector2D(a.x - b.x, a.y - b.y) }
	public static func * (a: SGVector2D, s: Double) -> SGVector2D { return SGVector2D(a.x * s, a.y * s) }
	public static func / (a: SGVector2D, s: Double) -> SGVector2D { return SGVector2D(a.x / s, a.y / s) }
	public static prefix func - (a: SGVector2D) -> SGVector2D { return SGVector2D(-a.x, -a.y) }
	public static func += (a: inout SGVector2D, b: SGVector2D) { a = a + b }
	public static func -= (a: inout SGVector2D, b: SGVector2D) { a = a - b }
	public static func *= (a: inout SGVector2D, s: Double) { a = a * s }
	public static func /= (a: inout SGVector2D, s: Double) { a = a / s }

	public var length: Double { return (x * x + y * y).squareRoot() }

	public var normalized: SGVector2D
	{
		let len = length
		return len > 0 ? self / len : self
	}

	public func dot(_ other: SGVector2D) -> Double { return x * other.x + y * other.y }

	public func clampedLength(_ maxLength: Double) -> SGVector2D
	{
		let len = length
		return len > maxLength && len > 0 ? self * (maxLength / len) : self
	}

	//Gira no sentido do eixo y para baixo (positivo = horario na tela)
	public func rotated(by angle: Double) -> SGVector2D
	{
		let c = cos(angle)
		let s = sin(angle)
		return SGVector2D(x * c - y * s, x * s + y * c)
	}

	public func lerp(_ target: SGVector2D, _ t: Double) -> SGVector2D
	{
		return SGVector2D(x + (target.x - x) * t, y + (target.y - y) * t)
	}
}

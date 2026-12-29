/***********************************************************************
*Name: SGObb
*Description: oriented bounding box, a rectangle free to turn. SGAabb is
*             enough while a body stays square with the world; the axis-
*             aligned box of a car turned 45 degrees carries a third of
*             its length of air at the corners, and a crash decided from
*             it fires with a visible gap. overlaps is the separating
*             axis theorem over the four axes of the two boxes, with a
*             cheap centre-distance rejection first and no allocation.
*             Ported from the Dart Obb.
*Author: Silvano Malfatti
************************************************************************/

import Foundation

public struct SGObb: Equatable, CustomStringConvertible
{
	public var center: SGVector2D
	//Meias medidas nos eixos da propria caixa
	public var halfWidth: Double
	public var halfHeight: Double
	//Giro em torno do centro, em radianos, como o de SGTransform2D
	public var rotation: Double

	public init(center: SGVector2D, halfWidth: Double, halfHeight: Double, rotation: Double = 0)
	{
		self.center = center
		self.halfWidth = halfWidth
		self.halfHeight = halfHeight
		self.rotation = rotation
	}

	public init(_ box: SGAabb, rotation: Double = 0)
	{
		self.init(center: box.center, halfWidth: box.width / 2, halfHeight: box.height / 2, rotation: rotation)
	}

	//Raio de um circulo que com certeza contem a caixa: a soma nunca e menor
	//que a diagonal e nao custa raiz
	public var reach: Double { return halfWidth + halfHeight }

	/***********************************************************
	*Name: overlaps
	*Description: as duas caixas se cruzam? Bordas que so se tocam nao
	*             contam. Sai no primeiro eixo que as separa.
	*Parameters: SGObb
	*Return: Bool
	************************************************************/
	public func overlaps(_ other: SGObb) -> Bool
	{
		guard isNear(other) else { return false }
		let pair = Pair(self, other)
		return pair.overlap(pair.c1, pair.s1) > 0 && pair.overlap(-pair.s1, pair.c1) > 0
			&& pair.overlap(pair.c2, pair.s2) > 0 && pair.overlap(-pair.s2, pair.c2) > 0
	}

	/***********************************************************
	*Name: separation
	*Description: o menor deslocamento que tira ESTA caixa de dentro da
	*             outra, ou nil se nao se cruzam. A direcao e a normal do
	*             contato: um raspao separa de lado, uma batida de frente ao
	*             longo do caminho.
	*Parameters: SGObb
	*Return: SGVector2D?
	************************************************************/
	public func separation(from other: SGObb) -> SGVector2D?
	{
		guard isNear(other) else { return nil }
		let pair = Pair(self, other)
		var least = Double.infinity
		var axis = SGVector2D.zero

		for index in 0 ..< 4
		{
			let candidate = pair.axis(index)
			let overlap = pair.overlap(candidate.x, candidate.y)
			if overlap <= 0 { return nil }
			if overlap < least
			{
				least = overlap
				axis = candidate
			}
		}

		//Aponta para longe da outra: e esta que se move
		let towards = pair.dx * axis.x + pair.dy * axis.y > 0
		return axis * (towards ? -least : least)
	}

	public func contains(_ point: SGVector2D) -> Bool
	{
		let d = point - center
		let c = cos(rotation)
		let s = sin(rotation)
		return abs(d.x * c + d.y * s) <= halfWidth && abs(-d.x * s + d.y * c) <= halfHeight
	}

	//A menor caixa alinhada aos eixos que contem esta, para a fase larga
	public var bounds: SGAabb
	{
		let c = abs(cos(rotation))
		let s = abs(sin(rotation))
		return SGAabb(center: center, width: 2 * (halfWidth * c + halfHeight * s), height: 2 * (halfWidth * s + halfHeight * c))
	}

	public func translated(_ delta: SGVector2D) -> SGObb
	{
		return SGObb(center: center + delta, halfWidth: halfWidth, halfHeight: halfHeight, rotation: rotation)
	}

	public func turned(to rotation: Double) -> SGObb
	{
		return SGObb(center: center, halfWidth: halfWidth, halfHeight: halfHeight, rotation: rotation)
	}

	public var description: String { return "SGObb(\(center), \(halfWidth), \(halfHeight), \(rotation))" }

	private func isNear(_ other: SGObb) -> Bool
	{
		let d = other.center - center
		let far = reach + other.reach
		return d.dot(d) < far * far
	}

	//As duas caixas com senos e cossenos calculados uma vez so
	private struct Pair
	{
		let a: SGObb
		let b: SGObb
		let dx: Double
		let dy: Double
		let c1: Double
		let s1: Double
		let c2: Double
		let s2: Double

		init(_ a: SGObb, _ b: SGObb)
		{
			self.a = a
			self.b = b
			dx = b.center.x - a.center.x
			dy = b.center.y - a.center.y
			c1 = cos(a.rotation)
			s1 = sin(a.rotation)
			c2 = cos(b.rotation)
			s2 = sin(b.rotation)
		}

		func axis(_ index: Int) -> SGVector2D
		{
			switch index
			{
			case 0: return SGVector2D(c1, s1)
			case 1: return SGVector2D(-s1, c1)
			case 2: return SGVector2D(c2, s2)
			default: return SGVector2D(-s2, c2)
			}
		}

		//Quanto as projecoes se cobrem no eixo unitario: zero ou menos quando
		//ele separa as caixas
		func overlap(_ ax: Double, _ ay: Double) -> Double
		{
			let reachA = a.halfWidth * abs(c1 * ax + s1 * ay) + a.halfHeight * abs(-s1 * ax + c1 * ay)
			let reachB = b.halfWidth * abs(c2 * ax + s2 * ay) + b.halfHeight * abs(-s2 * ax + c2 * ay)
			return reachA + reachB - abs(dx * ax + dy * ay)
		}
	}
}

/***********************************************************************
*Name: SGAabb / SGCircle / SGUniformGrid
*Description: axis-aligned boxes and circles with overlap, containment,
*             intersection and the minimum translation that separates two
*             boxes; and a uniform grid broad phase that answers "what is
*             near this box" without testing every pair. query(into:)
*             reuses the caller's array and a stamp per item avoids
*             duplicates without a set. Ported from the Dart collision
*             package.
*Author: Silvano Malfatti
************************************************************************/

import CoreGraphics
import Foundation

public struct SGAabb: Equatable, CustomStringConvertible
{
	public var left: Double
	public var top: Double
	public var right: Double
	public var bottom: Double

	public init(_ left: Double, _ top: Double, _ right: Double, _ bottom: Double)
	{
		self.left = left; self.top = top; self.right = right; self.bottom = bottom
	}

	public init(center: SGVector2D, width: Double, height: Double)
	{
		self.init(center.x - width / 2, center.y - height / 2, center.x + width / 2, center.y + height / 2)
	}

	public init(_ rect: CGRect)
	{
		self.init(Double(rect.minX), Double(rect.minY), Double(rect.maxX), Double(rect.maxY))
	}

	public var width: Double { return right - left }
	public var height: Double { return bottom - top }
	public var center: SGVector2D { return SGVector2D((left + right) / 2, (top + bottom) / 2) }
	public var rect: CGRect { return CGRect(x: left, y: top, width: width, height: height) }

	public func overlaps(_ other: SGAabb) -> Bool
	{
		return left < other.right && right > other.left && top < other.bottom && bottom > other.top
	}

	public func contains(_ point: SGVector2D) -> Bool
	{
		return point.x >= left && point.x < right && point.y >= top && point.y < bottom
	}

	public func contains(_ other: SGAabb) -> Bool
	{
		return other.left >= left && other.right <= right && other.top >= top && other.bottom <= bottom
	}

	public func intersection(_ other: SGAabb) -> SGAabb?
	{
		guard overlaps(other) else { return nil }
		return SGAabb(max(left, other.left), max(top, other.top), min(right, other.right), min(bottom, other.bottom))
	}

	public func union(_ other: SGAabb) -> SGAabb
	{
		return SGAabb(min(left, other.left), min(top, other.top), max(right, other.right), max(bottom, other.bottom))
	}

	public func translated(_ delta: SGVector2D) -> SGAabb
	{
		return SGAabb(left + delta.x, top + delta.y, right + delta.x, bottom + delta.y)
	}

	public func inflated(_ amount: Double) -> SGAabb
	{
		return SGAabb(left - amount, top - amount, right + amount, bottom + amount)
	}

	//O menor deslocamento que tira ESTA caixa de dentro da outra (MTV)
	public func separation(from other: SGAabb) -> SGVector2D?
	{
		guard let inter = intersection(other) else { return nil }
		if inter.width < inter.height
		{
			return SGVector2D(center.x < other.center.x ? -inter.width : inter.width, 0)
		}
		return SGVector2D(0, center.y < other.center.y ? -inter.height : inter.height)
	}

	public var description: String { return "SGAabb(\(left), \(top), \(right), \(bottom))" }
}

public struct SGCircle: Equatable
{
	public var center: SGVector2D
	public var radius: Double

	public init(center: SGVector2D, radius: Double)
	{
		self.center = center
		self.radius = radius
	}

	public func overlaps(_ other: SGCircle) -> Bool
	{
		let r = radius + other.radius
		let d = center - other.center
		return d.dot(d) < r * r
	}

	public func contains(_ point: SGVector2D) -> Bool
	{
		let d = center - point
		return d.dot(d) < radius * radius
	}

	public func overlaps(_ box: SGAabb) -> Bool
	{
		let closestX = min(max(center.x, box.left), box.right)
		let closestY = min(max(center.y, box.top), box.bottom)
		let dx = center.x - closestX
		let dy = center.y - closestY
		return dx * dx + dy * dy < radius * radius
	}

	public var bounds: SGAabb { return SGAabb(center: center, width: radius * 2, height: radius * 2) }

	public func translated(_ delta: SGVector2D) -> SGCircle
	{
		return SGCircle(center: center + delta, radius: radius)
	}
}

public final class SGUniformGrid<T>
{
	public let cellSize: Double
	private var items: [T] = []
	private var stamps: [Int] = []
	private var cells: [Int: [Int]] = [:]
	private var stamp = 0

	public init(cellSize: Double)
	{
		self.cellSize = max(1e-9, cellSize)
	}

	public var count: Int { return items.count }

	//Esvazia mantendo os baldes alocados
	public func clear()
	{
		items.removeAll(keepingCapacity: true)
		for key in cells.keys
		{
			cells[key]?.removeAll(keepingCapacity: true)
		}
	}

	public func insert(_ item: T, _ bounds: SGAabb)
	{
		let index = items.count
		items.append(item)
		if stamps.count <= index { stamps.append(0) } else { stamps[index] = 0 }

		let minX = Int((bounds.left / cellSize).rounded(.down))
		let maxX = Int((bounds.right / cellSize).rounded(.down))
		let minY = Int((bounds.top / cellSize).rounded(.down))
		let maxY = Int((bounds.bottom / cellSize).rounded(.down))
		for y in minY ... maxY
		{
			for x in minX ... maxX
			{
				cells[SGUniformGrid.key(x, y), default: []].append(index)
			}
		}
	}

	//Tudo que toca algum balde da caixa, sem repeticao, no array dado
	@discardableResult
	public func query(_ bounds: SGAabb, into result: inout [T]) -> [T]
	{
		result.removeAll(keepingCapacity: true)
		stamp += 1
		let current = stamp

		let minX = Int((bounds.left / cellSize).rounded(.down))
		let maxX = Int((bounds.right / cellSize).rounded(.down))
		let minY = Int((bounds.top / cellSize).rounded(.down))
		let maxY = Int((bounds.bottom / cellSize).rounded(.down))
		for y in minY ... maxY
		{
			for x in minX ... maxX
			{
				guard let bucket = cells[SGUniformGrid.key(x, y)] else { continue }
				for index in bucket where stamps[index] != current
				{
					stamps[index] = current
					result.append(items[index])
				}
			}
		}
		return result
	}

	public func query(_ bounds: SGAabb) -> [T]
	{
		var result: [T] = []
		query(bounds, into: &result)
		return result
	}

	private static func key(_ x: Int, _ y: Int) -> Int
	{
		return (x & 0xFFFF) << 16 | (y & 0xFFFF)
	}
}

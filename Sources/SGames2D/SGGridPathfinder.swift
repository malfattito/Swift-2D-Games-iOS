/***********************************************************************
*Name: SGGridPathfinder
*Description: A* over grid cells, 4 or 8 directions, never cutting a
*             corner around a blocked cell, with a cap on expansions. The
*             cost, parent, seen and closed arrays and the binary heap are
*             allocated once and reused between calls (a generation stamp
*             says which entries belong to the current search), so only the
*             resulting path allocates. Ported from the Dart GridPathfinder.
*Author: Silvano Malfatti
************************************************************************/

import Foundation

public final class SGGridPathfinder
{
	public let columns: Int
	public let rows: Int
	public let isWalkable: (Int, Int) -> Bool
	public let diagonals: Bool
	public let maxExpansions: Int

	private static let diagonalCost = 1.41421356
	private let moveDx: [Int]
	private let moveDy: [Int]
	private var cost: [Double]
	private var cameFrom: [Int]
	private var seen: [Int]
	private var closed: [Int]
	private var generation = 0

	private var heapPriority: [Double] = []
	private var heapKey: [Int] = []
	private var heapSequence: [Int] = []
	private var sequence = 0

	public init(columns: Int, rows: Int, diagonals: Bool = false, maxExpansions: Int = 20000,
	            isWalkable: @escaping (Int, Int) -> Bool)
	{
		self.columns = max(1, columns)
		self.rows = max(1, rows)
		self.isWalkable = isWalkable
		self.diagonals = diagonals
		self.maxExpansions = maxExpansions
		moveDx = diagonals ? [1, -1, 0, 0, 1, 1, -1, -1] : [1, -1, 0, 0]
		moveDy = diagonals ? [0, 0, 1, -1, 1, -1, 1, -1] : [0, 0, 1, -1]
		let count = self.columns * self.rows
		cost = [Double](repeating: 0, count: count)
		cameFrom = [Int](repeating: 0, count: count)
		seen = [Int](repeating: 0, count: count)
		closed = [Int](repeating: 0, count: count)
	}

	//O caminho do inicio ao alvo, sem o inicio; vazio quando nao ha
	public func find(from start: SGCell, to goal: SGCell) -> [SGCell]
	{
		guard inside(start.column, start.row), inside(goal.column, goal.row) else { return [] }
		guard isWalkable(goal.column, goal.row) else { return [] }
		if start == goal { return [] }

		beginGeneration()
		let startKey = key(start.column, start.row)
		let goalKey = key(goal.column, goal.row)
		seen[startKey] = generation
		cost[startKey] = 0
		cameFrom[startKey] = startKey
		push(startKey, heuristic(start.column, start.row, goal.column, goal.row))

		var expansions = 0
		while !heapKey.isEmpty && expansions < maxExpansions
		{
			let current = pop()
			if closed[current] == generation { continue }
			if current == goalKey { return reconstruct(startKey, goalKey) }
			closed[current] = generation
			expansions += 1

			let cc = current % columns
			let cr = current / columns
			let currentCost = cost[current]

			for m in 0 ..< moveDx.count
			{
				let dc = moveDx[m]
				let dr = moveDy[m]
				let nc = cc + dc
				let nr = cr + dr
				if !inside(nc, nr) || !isWalkable(nc, nr) { continue }

				let diagonal = dc != 0 && dr != 0
				if diagonal && (!isWalkable(cc + dc, cr) || !isWalkable(cc, cr + dr)) { continue }

				let next = key(nc, nr)
				let newCost = currentCost + (diagonal ? SGGridPathfinder.diagonalCost : 1.0)
				if seen[next] == generation && cost[next] <= newCost { continue }

				seen[next] = generation
				cost[next] = newCost
				cameFrom[next] = current
				push(next, newCost + heuristic(nc, nr, goal.column, goal.row))
			}
		}
		return []
	}

	private func inside(_ c: Int, _ r: Int) -> Bool
	{
		return c >= 0 && c < columns && r >= 0 && r < rows
	}

	private func key(_ c: Int, _ r: Int) -> Int
	{
		return r * columns + c
	}

	private func heuristic(_ c: Int, _ r: Int, _ gc: Int, _ gr: Int) -> Double
	{
		let dx = abs(c - gc)
		let dy = abs(r - gr)
		if !diagonals { return Double(dx + dy) }
		let diagonal = min(dx, dy)
		return Double(diagonal) * SGGridPathfinder.diagonalCost + Double(dx + dy - 2 * diagonal)
	}

	private func reconstruct(_ start: Int, _ goal: Int) -> [SGCell]
	{
		var path: [SGCell] = []
		var current = goal
		while current != start
		{
			path.append(SGCell(current % columns, current / columns))
			current = cameFrom[current]
		}
		return path.reversed()
	}

	private func beginGeneration()
	{
		if generation == Int32.max
		{
			for i in seen.indices { seen[i] = 0; closed[i] = 0 }
			generation = 0
		}
		generation += 1
		heapPriority.removeAll(keepingCapacity: true)
		heapKey.removeAll(keepingCapacity: true)
		heapSequence.removeAll(keepingCapacity: true)
		sequence = 0
	}

	private func push(_ key: Int, _ priority: Double)
	{
		heapPriority.append(priority)
		heapKey.append(key)
		heapSequence.append(sequence)
		sequence += 1
		var i = heapKey.count - 1
		while i > 0
		{
			let parent = (i - 1) >> 1
			if !before(i, parent) { break }
			swap(i, parent)
			i = parent
		}
	}

	private func pop() -> Int
	{
		let key = heapKey[0]
		let last = heapKey.count - 1
		if last > 0
		{
			heapPriority[0] = heapPriority[last]
			heapKey[0] = heapKey[last]
			heapSequence[0] = heapSequence[last]
		}
		heapPriority.removeLast()
		heapKey.removeLast()
		heapSequence.removeLast()

		var i = 0
		let size = heapKey.count
		while true
		{
			let left = 2 * i + 1
			if left >= size { break }
			let right = left + 1
			var best = left
			if right < size && before(right, left) { best = right }
			if !before(best, i) { break }
			swap(i, best)
			i = best
		}
		return key
	}

	private func before(_ a: Int, _ b: Int) -> Bool
	{
		if heapPriority[a] != heapPriority[b] { return heapPriority[a] < heapPriority[b] }
		return heapSequence[a] > heapSequence[b]
	}

	private func swap(_ a: Int, _ b: Int)
	{
		heapPriority.swapAt(a, b)
		heapKey.swapAt(a, b)
		heapSequence.swapAt(a, b)
	}
}

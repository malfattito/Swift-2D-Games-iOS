/***********************************************************************
*Name: SGRigidBody / SGPlatformerBody
*Description: two behaviors that move their node. SGRigidBody integrates
*             velocity, acceleration, gravity and a frame-rate independent
*             drag. SGPlatformerBody is the side-scroller body: gravity,
*             jump, horizontal move and axis-by-axis collision against the
*             filled cells of a tile layer, sweeping every cell between the
*             old and the new edge so a fast fall never tunnels through a
*             one-tile platform. Ported from the Dart physics package.
*Author: Silvano Malfatti
************************************************************************/

import Foundation

public final class SGRigidBody: SGBehavior
{
	public var velocity: SGVector2D
	public var acceleration: SGVector2D
	public var gravity: SGVector2D
	public var drag: Double
	public var maxSpeed: Double
	public var mass: Double

	public init(velocity: SGVector2D = .zero, acceleration: SGVector2D = .zero, gravity: SGVector2D = .zero,
	            drag: Double = 0, maxSpeed: Double = .infinity, mass: Double = 1)
	{
		self.velocity = velocity
		self.acceleration = acceleration
		self.gravity = gravity
		self.drag = drag
		self.maxSpeed = maxSpeed
		self.mass = max(1e-9, mass)
	}

	public func applyForce(_ force: SGVector2D)
	{
		acceleration += force / mass
	}

	public func applyImpulse(_ impulse: SGVector2D)
	{
		velocity += impulse / mass
	}

	public override func update(_ dt: TimeInterval)
	{
		guard let node = owner else { return }
		velocity += (acceleration + gravity) * dt
		if drag > 0
		{
			velocity = velocity * exp(-drag * dt)
		}
		velocity = velocity.clampedLength(maxSpeed)
		node.position += velocity * dt
		acceleration = .zero
	}
}

public final class SGPlatformerBody: SGBehavior
{
	public var layer: SGTileLayer
	public var hitbox: SGAabb
	public var gravity: Double
	public var maxFallSpeed: Double
	public var velocity = SGVector2D.zero
	public var onLanded: (() -> Void)?
	public var onWall: ((Int) -> Void)?
	private let isSolidCell: ((Int, Int) -> Bool)?
	private var grounded = false

	private static let epsilon = 0.001
	private static let groundProbe = 0.5

	public init(layer: SGTileLayer, hitbox: SGAabb, gravity: Double = 2200, maxFallSpeed: Double = 1400,
	            isSolidCell: ((Int, Int) -> Bool)? = nil)
	{
		self.layer = layer
		self.hitbox = hitbox
		self.gravity = gravity
		self.maxFallSpeed = maxFallSpeed
		self.isSolidCell = isSolidCell
	}

	public var isGrounded: Bool { return grounded }
	public var isRising: Bool { return velocity.y < 0 }
	public var isFalling: Bool { return velocity.y > 0 && !grounded }

	public var worldBox: SGAabb
	{
		return hitbox.translated(owner?.position ?? .zero)
	}

	public func moveHorizontal(_ speed: Double)
	{
		velocity.x = speed
	}

	@discardableResult
	public func jump(_ speed: Double, force: Bool = false) -> Bool
	{
		if !grounded && !force { return false }
		velocity.y = -abs(speed)
		grounded = false
		return true
	}

	public func halt()
	{
		velocity = .zero
	}

	public override func update(_ dt: TimeInterval)
	{
		guard let node = owner else { return }

		if !grounded || velocity.y != 0
		{
			velocity.y = min(velocity.y + gravity * dt, maxFallSpeed)
		}

		var position = node.position
		let layerPosition = layer.position

		if velocity.x != 0
		{
			let before = hitbox.translated(position - layerPosition)
			position.x += velocity.x * dt
			let box = hitbox.translated(position - layerPosition)
			let side = velocity.x > 0 ? 1 : -1
			if let blocked = resolveHorizontal(before, box, side)
			{
				position.x = blocked + layerPosition.x
				velocity.x = 0
				onWall?(side)
			}
		}

		let wasGrounded = grounded
		grounded = false
		let before = hitbox.translated(position - layerPosition)
		position.y += velocity.y * dt
		let box = hitbox.translated(position - layerPosition)

		if velocity.y >= 0
		{
			if let floorY = resolveDown(before, box)
			{
				position.y = floorY - hitbox.bottom + layerPosition.y
				velocity.y = 0
				grounded = true
			}
		}
		else if let ceilingY = resolveUp(before, box)
		{
			position.y = ceilingY - hitbox.top + layerPosition.y
			velocity.y = 0
		}

		node.position = position
		if grounded && !wasGrounded
		{
			onLanded?()
		}
	}

	private func solid(_ column: Int, _ row: Int) -> Bool
	{
		if !layer.wrapX && (column < 0 || column >= layer.map.columns) { return false }
		if !layer.wrapY && (row < 0 || row >= layer.map.rows) { return false }
		if let custom = isSolidCell { return custom(column, row) }
		return layer.map.isFilled(column, row)
	}

	private func resolveHorizontal(_ before: SGAabb, _ box: SGAabb, _ side: Int) -> Double?
	{
		let tw = layer.tileScreenWidth
		let th = layer.tileScreenHeight
		let sx = layer.scroll.x
		let sy = layer.scroll.y
		let e = SGPlatformerBody.epsilon
		let firstRow = Int(((box.top + e - sy) / th).rounded(.down))
		let lastRow = Int(((box.bottom - e - sy) / th).rounded(.down))
		let fromColumn: Int
		let toColumn: Int
		if side > 0
		{
			fromColumn = Int(((before.right - e - sx) / tw).rounded(.down))
			toColumn = Int(((box.right - e - sx) / tw).rounded(.down))
		}
		else
		{
			fromColumn = Int(((before.left + e - sx) / tw).rounded(.down))
			toColumn = Int(((box.left + e - sx) / tw).rounded(.down))
		}

		var column = fromColumn
		while side > 0 ? column <= toColumn : column >= toColumn
		{
			if firstRow <= lastRow
			{
				for row in firstRow ... lastRow where solid(column, row)
				{
					let cellLeft = sx + Double(column) * tw
					let newLeft = side > 0 ? cellLeft - box.width : cellLeft + tw
					return newLeft - hitbox.left
				}
			}
			column += side
		}
		return nil
	}

	private func resolveDown(_ before: SGAabb, _ box: SGAabb) -> Double?
	{
		let tw = layer.tileScreenWidth
		let th = layer.tileScreenHeight
		let sx = layer.scroll.x
		let sy = layer.scroll.y
		let e = SGPlatformerBody.epsilon
		let fromRow = Int(((before.bottom - sy) / th).rounded(.down))
		let toRow = Int(((box.bottom + SGPlatformerBody.groundProbe - sy) / th).rounded(.down))
		let firstColumn = Int(((box.left + e - sx) / tw).rounded(.down))
		let lastColumn = Int(((box.right - e - sx) / tw).rounded(.down))
		guard fromRow <= toRow, firstColumn <= lastColumn else { return nil }
		for row in fromRow ... toRow
		{
			for column in firstColumn ... lastColumn where solid(column, row)
			{
				return sy + Double(row) * th
			}
		}
		return nil
	}

	private func resolveUp(_ before: SGAabb, _ box: SGAabb) -> Double?
	{
		let tw = layer.tileScreenWidth
		let th = layer.tileScreenHeight
		let sx = layer.scroll.x
		let sy = layer.scroll.y
		let e = SGPlatformerBody.epsilon
		let fromRow = Int(((before.top - e - sy) / th).rounded(.down))
		let toRow = Int(((box.top + e - sy) / th).rounded(.down))
		let firstColumn = Int(((box.left + e - sx) / tw).rounded(.down))
		let lastColumn = Int(((box.right - e - sx) / tw).rounded(.down))
		guard firstColumn <= lastColumn else { return nil }
		var row = fromRow
		while row >= toRow
		{
			for column in firstColumn ... lastColumn where solid(column, row)
			{
				return sy + Double(row + 1) * th
			}
			row -= 1
		}
		return nil
	}
}

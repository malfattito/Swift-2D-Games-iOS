/***********************************************************************
*Name: SGRandom / SGObjectPool / SGParticleEmitter
*Description: a seedable random generator (xorshift) so effects are
*             reproducible in tests; a pool that hands out recycled
*             objects; and a particle emitter node with mutable particle
*             state, a free-index stack and a pre-computed colour ramp, so
*             a burst allocates nothing. budget scales emission for the
*             quality tier. Ported from the Dart particles package.
*Author: Silvano Malfatti
************************************************************************/

import CoreGraphics
import Foundation

public struct SGRandom: RandomNumberGenerator
{
	private var state: UInt64

	public init(seed: UInt64)
	{
		state = seed == 0 ? 0x9E3779B97F4A7C15 : seed
	}

	public mutating func next() -> UInt64
	{
		state ^= state << 13
		state ^= state >> 7
		state ^= state << 17
		return state
	}

	//Em [0, 1)
	public mutating func nextDouble() -> Double
	{
		return Double(next() >> 11) / Double(1 << 53)
	}
}

public final class SGObjectPool<T: AnyObject>
{
	private let create: () -> T
	private let reset: ((T) -> Void)?
	private var free: [T] = []
	private var inUse: [ObjectIdentifier: T] = [:]

	public init(preallocate: Int = 0, reset: ((T) -> Void)? = nil, create: @escaping () -> T)
	{
		self.create = create
		self.reset = reset
		for _ in 0 ..< max(0, preallocate) { free.append(create()) }
	}

	public var active: [T] { return Array(inUse.values) }
	public var activeCount: Int { return inUse.count }
	public var freeCount: Int { return free.count }

	public func acquire() -> T
	{
		let item = free.popLast() ?? create()
		reset?(item)
		inUse[ObjectIdentifier(item)] = item
		return item
	}

	public func release(_ item: T)
	{
		if inUse.removeValue(forKey: ObjectIdentifier(item)) != nil
		{
			free.append(item)
		}
	}

	public func releaseAll()
	{
		free.append(contentsOf: inUse.values)
		inUse.removeAll()
	}
}

public struct SGParticle
{
	public var x = 0.0, y = 0.0, vx = 0.0, vy = 0.0
	public var life = 0.0
	public var maxLife = 1.0

	public var isAlive: Bool { return life > 0 }
	public var position: SGVector2D { return SGVector2D(x, y) }
	//0 ao nascer, 1 ao morrer
	public var age: Double { return maxLife <= 0 ? 1 : min(1, max(0, 1 - life / maxLife)) }
}

public final class SGParticleEmitter: SGNode
{
	public static let rampSteps = 32

	public let maxParticles: Int
	public var emissionRate: Double
	public var lifeSpan: Double
	public var speed: Double
	public var spread: Double
	public var direction: Double
	public var gravity: SGVector2D
	public var startSize: Double
	public var endSize: Double
	public var budget: Double
	public var emitting: Bool

	public var startColor: SGColor { didSet { if startColor != oldValue { rebuildRamp() } } }
	public var endColor: SGColor { didSet { if endColor != oldValue { rebuildRamp() } } }

	private var random: SGRandom
	private var particles: [SGParticle]
	private var free: [Int]
	private var ramp: [SGPaint] = []
	private var emitDebt = 0.0

	public init(maxParticles: Int = 200, emissionRate: Double = 50, lifeSpan: Double = 1, speed: Double = 120,
	            spread: Double = .pi * 2, direction: Double = -.pi / 2, gravity: SGVector2D = .zero,
	            startSize: Double = 6, endSize: Double = 0,
	            startColor: SGColor = SGColor(argb: 0xFFFFC857), endColor: SGColor = SGColor(argb: 0x00FF5A36),
	            budget: Double = 1, emitting: Bool = true, seed: UInt64 = 1, name: String? = nil)
	{
		self.maxParticles = max(1, maxParticles)
		self.emissionRate = emissionRate
		self.lifeSpan = lifeSpan
		self.speed = speed
		self.spread = spread
		self.direction = direction
		self.gravity = gravity
		self.startSize = startSize
		self.endSize = endSize
		self.budget = budget
		self.emitting = emitting
		self.startColor = startColor
		self.endColor = endColor
		random = SGRandom(seed: seed)
		particles = [SGParticle](repeating: SGParticle(), count: self.maxParticles)
		free = (0 ..< self.maxParticles).reversed()
		super.init(name: name)
		rebuildRamp()
	}

	public var aliveCount: Int { return maxParticles - free.count }
	public var allParticles: [SGParticle] { return particles }

	//Solta `count` particulas de uma vez (escaladas pelo orcamento)
	public func burst(_ count: Int)
	{
		let scaled = Int((Double(count) * budget).rounded())
		var i = 0
		while i < scaled && !free.isEmpty
		{
			spawn()
			i += 1
		}
	}

	public func clear()
	{
		free.removeAll(keepingCapacity: true)
		var i = maxParticles - 1
		while i >= 0
		{
			particles[i].life = 0
			free.append(i)
			i -= 1
		}
		emitDebt = 0
	}

	public override func onUpdate(_ dt: TimeInterval)
	{
		if emitting
		{
			emitDebt += emissionRate * budget * dt
			while emitDebt >= 1
			{
				if !free.isEmpty { spawn() }
				emitDebt -= 1
			}
		}

		let gx = gravity.x * dt
		let gy = gravity.y * dt
		for i in 0 ..< particles.count
		{
			if particles[i].life <= 0 { continue }
			particles[i].life -= dt
			if particles[i].life <= 0
			{
				particles[i].life = 0
				free.append(i)
				continue
			}
			particles[i].vx += gx
			particles[i].vy += gy
			particles[i].x += particles[i].vx * dt
			particles[i].y += particles[i].vy * dt
		}
	}

	public override func onRender(_ renderer: SGRenderer)
	{
		let sizeDelta = endSize - startSize
		let lastStep = SGParticleEmitter.rampSteps - 1
		for p in particles where p.life > 0
		{
			let t = p.age
			let size = startSize + sizeDelta * t
			renderer.drawCircle(center: SGVector2D(p.x, p.y), radius: size, ramp[Int((t * Double(lastStep)).rounded())])
		}
	}

	private func spawn()
	{
		let index = free.removeLast()
		let angle = direction + (random.nextDouble() - 0.5) * spread
		let magnitude = speed * (0.5 + random.nextDouble() * 0.5)
		particles[index].x = 0
		particles[index].y = 0
		particles[index].vx = cos(angle) * magnitude
		particles[index].vy = sin(angle) * magnitude
		particles[index].maxLife = lifeSpan * (0.6 + random.nextDouble() * 0.4)
		particles[index].life = particles[index].maxLife
	}

	private func rebuildRamp()
	{
		ramp.removeAll(keepingCapacity: true)
		for i in 0 ..< SGParticleEmitter.rampSteps
		{
			let t = Double(i) / Double(SGParticleEmitter.rampSteps - 1)
			ramp.append(.fill(SGColor(red: startColor.red + (endColor.red - startColor.red) * t,
			                          green: startColor.green + (endColor.green - startColor.green) * t,
			                          blue: startColor.blue + (endColor.blue - startColor.blue) * t,
			                          alpha: startColor.alpha + (endColor.alpha - startColor.alpha) * t)))
		}
	}
}

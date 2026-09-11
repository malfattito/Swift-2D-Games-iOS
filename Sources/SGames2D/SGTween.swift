/***********************************************************************
*Name: SGTween / SGEasing
*Description: animates a value from 0 to 1 over a duration in game time,
*             shaped by an easing curve, and hands each value to a closure.
*             SGTweenManager runs the tweens of a scene and accepts new ones
*             from inside a callback.
*Author: Silvano Malfatti
************************************************************************/

import Foundation

public enum SGEasing
{
	case linear
	case quadIn, quadOut, quadInOut
	case cubicIn, cubicOut, cubicInOut
	case sineIn, sineOut, sineInOut
	case backIn, backOut
	case bounceOut
	case elasticOut

	// swiftlint:disable:next cyclomatic_complexity
	public func apply(_ t: Double) -> Double
	{
		let x = min(1, max(0, t))
		switch self
		{
		case .linear: return x
		case .quadIn: return x * x
		case .quadOut: return 1 - (1 - x) * (1 - x)
		case .quadInOut: return x < 0.5 ? 2 * x * x : 1 - pow(-2 * x + 2, 2) / 2
		case .cubicIn: return x * x * x
		case .cubicOut: return 1 - pow(1 - x, 3)
		case .cubicInOut: return x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2
		case .sineIn: return 1 - cos(x * Double.pi / 2)
		case .sineOut: return sin(x * Double.pi / 2)
		case .sineInOut: return -(cos(Double.pi * x) - 1) / 2
		case .backIn:
			let c1 = 1.70158
			return (c1 + 1) * x * x * x - c1 * x * x
		case .backOut:
			let c1 = 1.70158
			return 1 + (c1 + 1) * pow(x - 1, 3) + c1 * pow(x - 1, 2)
		case .bounceOut:
			let n1 = 7.5625
			let d1 = 2.75
			if x < 1 / d1 { return n1 * x * x }
			if x < 2 / d1 { let y = x - 1.5 / d1; return n1 * y * y + 0.75 }
			if x < 2.5 / d1 { let y = x - 2.25 / d1; return n1 * y * y + 0.9375 }
			let y = x - 2.625 / d1
			return n1 * y * y + 0.984375
		case .elasticOut:
			if x == 0 || x == 1 { return x }
			let c4 = (2 * Double.pi) / 3
			return pow(2, -10 * x) * sin((x * 10 - 0.75) * c4) + 1
		}
	}
}

public final class SGTween
{
	public let duration: TimeInterval
	public let delay: TimeInterval
	public let easing: SGEasing
	private let onUpdate: (Double) -> Void
	public var onComplete: (() -> Void)?

	private var elapsed: TimeInterval = 0
	public private(set) var isFinished = false
	public private(set) var isCancelled = false

	public init(duration: TimeInterval, delay: TimeInterval = 0, easing: SGEasing = .linear,
	            onUpdate: @escaping (Double) -> Void, onComplete: (() -> Void)? = nil)
	{
		self.duration = max(0, duration)
		self.delay = max(0, delay)
		self.easing = easing
		self.onUpdate = onUpdate
		self.onComplete = onComplete
	}

	//Fracao do tempo decorrida (antes do easing), em [0, 1]
	public var progress: Double
	{
		guard duration > 0 else { return elapsed >= delay ? 1 : 0 }
		return min(1, max(0, (elapsed - delay) / duration))
	}

	public func cancel()
	{
		isCancelled = true
	}

	func update(_ dt: TimeInterval)
	{
		guard !isFinished, !isCancelled else { return }
		elapsed += dt
		if elapsed < delay { return }

		onUpdate(easing.apply(progress))

		if progress >= 1
		{
			isFinished = true
			onComplete?()
		}
	}
}

public final class SGTweenManager
{
	private var tweens: [SGTween] = []

	public init() {}

	public var count: Int { return tweens.count }

	@discardableResult
	public func add(_ tween: SGTween) -> SGTween
	{
		tweens.append(tween)
		return tween
	}

	//Interpola um numero de `from` a `to`
	@discardableResult
	public func value(from: Double, to: Double, duration: TimeInterval, delay: TimeInterval = 0,
	                  easing: SGEasing = .linear, _ apply: @escaping (Double) -> Void,
	                  onComplete: (() -> Void)? = nil) -> SGTween
	{
		return add(SGTween(duration: duration, delay: delay, easing: easing,
		                   onUpdate: { t in apply(from + (to - from) * t) }, onComplete: onComplete))
	}

	//Interpola um vetor (posicao, escala) de `from` a `to`
	@discardableResult
	public func vector(from: SGVector2D, to: SGVector2D, duration: TimeInterval, delay: TimeInterval = 0,
	                   easing: SGEasing = .linear, _ apply: @escaping (SGVector2D) -> Void,
	                   onComplete: (() -> Void)? = nil) -> SGTween
	{
		return add(SGTween(duration: duration, delay: delay, easing: easing,
		                   onUpdate: { t in apply(from.lerp(to, t)) }, onComplete: onComplete))
	}

	public func update(_ dt: TimeInterval)
	{
		//Indexado: tweens criados por um callback entram no fim e correm a
		//partir do proximo passo
		let count = tweens.count
		for index in 0 ..< count
		{
			tweens[index].update(dt)
		}
		tweens.removeAll { $0.isFinished || $0.isCancelled }
	}

	public func cancelAll()
	{
		for tween in tweens { tween.cancel() }
		tweens.removeAll()
	}
}

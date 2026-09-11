/***********************************************************************
*Name: SGAnimationController
*Description: the animations of a sprite, by index or by name, with the
*             one playing, restart/pause/resume and a completion callback
*             fired once when a non-looping animation reaches its end.
*             The first animation added plays by itself, as in the Java
*             engine.
*Author: Silvano Malfatti
************************************************************************/

import Foundation

public final class SGAnimationController
{
	public private(set) var animations: [SGAnimation] = []
	private var names: [String: Int] = [:]
	public private(set) var current = -1
	public private(set) var isPaused = false
	private var completed = false

	//Chamado uma vez quando a animacao corrente (sem loop) termina
	public var onComplete: ((SGAnimationController) -> Void)?

	public init() {}

	public var count: Int { return animations.count }
	public var currentAnimation: SGAnimation? { return current >= 0 && current < animations.count ? animations[current] : nil }

	//Quadro da folha a desenhar (0 sem animacao)
	public var frame: Int { return currentAnimation?.getCurrentFrameIndex() ?? 0 }

	public var isFinished: Bool { return currentAnimation?.isEnded() ?? true }

	@discardableResult
	public func add(_ animation: SGAnimation, name: String? = nil) -> Int
	{
		animations.append(animation)
		let index = animations.count - 1
		if let name = name { names[name] = index }
		if animations.count == 1
		{
			current = 0
			completed = false
		}
		return index
	}

	public func index(of name: String) -> Int?
	{
		return names[name]
	}

	//Toca uma animacao; a mesma que ja toca so recomeca se restart for true
	public func play(_ index: Int, restart: Bool = false)
	{
		guard index >= 0, index < animations.count else { return }
		if index == current && !restart { return }
		current = index
		animations[index].restart()
		completed = false
		isPaused = false
	}

	public func play(_ name: String, restart: Bool = false)
	{
		guard let index = names[name] else { return }
		play(index, restart: restart)
	}

	public func restart()
	{
		currentAnimation?.restart()
		completed = false
	}

	public func pause() { isPaused = true }
	public func resume() { isPaused = false }

	public func update()
	{
		guard !isPaused, let animation = currentAnimation else { return }
		animation.update()

		if !completed && animation.isEnded()
		{
			completed = true
			onComplete?(self)
		}
	}
}

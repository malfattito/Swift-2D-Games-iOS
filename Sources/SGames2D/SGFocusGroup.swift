/***********************************************************************
*Name: SGFocusGroup
*Description: keyboard / D-pad navigation over a list of focusable items
*             (menu buttons): moveUp/moveDown walk the list with an initial
*             delay and a repeat interval while held, confirm activates the
*             focused item, and the pointer moves the focus only when it
*             moves onto an item or presses it, so a resting finger does not
*             steal the focus from the remote; releasing the pointer over the
*             item it pressed activates it (a touch button).
*Author: Silvano Malfatti
************************************************************************/

import Foundation

public protocol SGFocusable: AnyObject
{
	func contains(_ point: SGVector2D) -> Bool
}

public final class SGFocusGroup
{
	public private(set) var items: [SGFocusable] = []
	public private(set) var focusedIndex = 0
	public var wraps = true

	//Repeticao com a tecla segurada, em segundos de jogo
	public var repeatDelay = 0.4
	public var repeatInterval = 0.15

	public var onFocusChange: ((Int) -> Void)?
	public var onActivate: ((Int) -> Void)?

	private var heldDirection = 0
	private var heldTime = 0.0
	private var nextRepeat = 0.0
	private var lastPointer = SGVector2D.zero
	private var pressedIndex: Int?

	public init(_ items: [SGFocusable] = [])
	{
		self.items = items
	}

	public var focused: SGFocusable? { return items.indices.contains(focusedIndex) ? items[focusedIndex] : nil }

	public func setItems(_ items: [SGFocusable])
	{
		self.items = items
		focusedIndex = min(focusedIndex, max(0, items.count - 1))
	}

	public func focus(_ index: Int)
	{
		guard items.indices.contains(index), index != focusedIndex else { return }
		focusedIndex = index
		onFocusChange?(index)
	}

	public func move(_ delta: Int)
	{
		guard !items.isEmpty else { return }
		var index = focusedIndex + delta
		if wraps
		{
			index = ((index % items.count) + items.count) % items.count
		}
		else
		{
			index = min(items.count - 1, max(0, index))
		}
		focus(index)
	}

	public func activate()
	{
		guard !items.isEmpty else { return }
		onActivate?(focusedIndex)
	}

	/***********************************************************
	*Name: update
	*Description: one fixed step: reads the map (moveUp/moveDown/confirm) and
	*             the pointer from the snapshot.
	*Parameters: SGInputMap, SGInputSnapshot, TimeInterval
	*Return: none
	************************************************************/
	public func update(_ map: SGInputMap, _ snapshot: SGInputSnapshot, _ dt: TimeInterval)
	{
		let direction = (map.isDown(.moveDown, snapshot) ? 1 : 0) - (map.isDown(.moveUp, snapshot) ? 1 : 0)

		if direction != heldDirection
		{
			heldDirection = direction
			heldTime = 0
			nextRepeat = repeatDelay
			if direction != 0 { move(direction) }
		}
		else if direction != 0
		{
			heldTime += dt
			while heldTime >= nextRepeat
			{
				move(direction)
				nextRepeat += repeatInterval
			}
		}

		//O ponteiro so rouba o foco ao MOVER sobre um item ou ao pressionar.
		//Pressionar marca o item; SOLTAR sobre o mesmo item ativa, como um
		//botao de toque: da para deslizar o dedo antes de escolher, e um dedo
		//que so pousa (ou sai do item) nao dispara nada
		let pointer = snapshot.pointer
		if pointer.position != lastPointer || pointer.justPressed
		{
			lastPointer = pointer.position
			if let index = items.firstIndex(where: { $0.contains(pointer.position) })
			{
				focus(index)
				if pointer.justPressed { pressedIndex = index }
			}
		}
		if pointer.justReleased
		{
			let armed = pressedIndex
			pressedIndex = nil
			if let index = items.firstIndex(where: { $0.contains(pointer.position) }), index == armed
			{
				focus(index)
				activate()
				return
			}
		}

		if map.justPressed(.confirm, snapshot)
		{
			activate()
		}
	}
}

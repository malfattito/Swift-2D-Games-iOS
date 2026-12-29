/***********************************************************************
*Name: SGInputState / SGInputSnapshot
*Description: SGInputState is written by the hosts (gamepad driver, on-screen
*             controls, tilt) between frames; at the first fixed step of a
*             frame the engine freezes it into an SGInputSnapshot, an
*             immutable value the scenes read. Edges (justPressed and
*             justReleased) exist only in that first step: the following
*             steps of the same frame see the same held keys and no edges,
*             so a tap counts exactly once at any display rate. Keys still
*             held when a scene is entered are suppressed until released.
*Author: Silvano Malfatti
************************************************************************/

import Foundation

public struct SGPointerState: Equatable
{
	public var position = SGVector2D.zero
	public var isDown = false
	public var justPressed = false
	public var justReleased = false
}

public struct SGInputCapabilities: Equatable
{
	public var hasTouch = true
	public var hasGamepad = false
	public var hasAnalogSticks = false
	public var hasTilt = false
	public var hasKeyboard = false

	//Menus por foco (direcional) fazem sentido sem ponteiro ou com controle
	public var prefersFocusNavigation: Bool { return hasGamepad || !hasTouch }

	public init() {}
}

public struct SGInputSnapshot
{
	public let down: Set<SGInputKey>
	public let justPressed: Set<SGInputKey>
	public let justReleased: Set<SGInputKey>
	public let axes: [SGInputAxis: Double]
	public let pointer: SGPointerState

	//O que foi digitado neste quadro (teclado fisico), para nomes e recordes
	public var text = ""

	public var anyKeyJustPressed: Bool { return !justPressed.isEmpty }

	public static let empty = SGInputSnapshot(down: [], justPressed: [], justReleased: [], axes: [:], pointer: SGPointerState())

	public func isDown(_ key: SGInputKey) -> Bool { return down.contains(key) }
	public func wasPressed(_ key: SGInputKey) -> Bool { return justPressed.contains(key) }
	public func wasReleased(_ key: SGInputKey) -> Bool { return justReleased.contains(key) }
	public func axis(_ axis: SGInputAxis) -> Double { return axes[axis] ?? 0 }

	//O mesmo estado sem as bordas (os passos seguintes do quadro)
	public var withoutEdges: SGInputSnapshot
	{
		if justPressed.isEmpty && justReleased.isEmpty && text.isEmpty && !pointer.justPressed && !pointer.justReleased
		{
			return self
		}
		var p = pointer
		p.justPressed = false
		p.justReleased = false
		return SGInputSnapshot(down: down, justPressed: [], justReleased: [], axes: axes, pointer: p)
	}
}

//Quem alimenta o estado a cada quadro (driver de controle, inclinacao)
public protocol SGInputSource: AnyObject
{
	func poll(into input: SGInputState)
}

public final class SGInputState
{
	private var held: Set<SGInputKey> = []
	private var pressedPending: Set<SGInputKey> = []
	private var releasedPending: Set<SGInputKey> = []
	private var suppressed: Set<SGInputKey> = []
	private var axes: [SGInputAxis: Double] = [:]
	private var textPending = ""

	private var pointerPosition = SGVector2D.zero
	private var pointerDown = false
	private var pointerPressedPending = false
	private var pointerReleasedPending = false

	public var capabilities = SGInputCapabilities()
	public private(set) var snapshot = SGInputSnapshot.empty

	public init() {}

	// ---- escrita pelo host ---------------------------------------------------------

	public func onKeyDown(_ key: SGInputKey)
	{
		if held.insert(key).inserted
		{
			pressedPending.insert(key)
		}
	}

	public func onKeyUp(_ key: SGInputKey)
	{
		if held.remove(key) != nil
		{
			releasedPending.insert(key)
		}
		suppressed.remove(key)
	}

	//Um botao pode ser um estado (isPressed) em vez de eventos
	public func setKey(_ key: SGInputKey, down: Bool)
	{
		if down { onKeyDown(key) } else { onKeyUp(key) }
	}

	public func onText(_ text: String)
	{
		textPending += text
	}

	public func onAxis(_ axis: SGInputAxis, _ value: Double)
	{
		axes[axis] = min(1, max(-1, value))
	}

	public func onPointerMove(_ position: SGVector2D)
	{
		pointerPosition = position
	}

	public func onPointerDown(_ position: SGVector2D)
	{
		pointerPosition = position
		if !pointerDown
		{
			pointerDown = true
			pointerPressedPending = true
		}
	}

	public func onPointerUp(_ position: SGVector2D)
	{
		pointerPosition = position
		if pointerDown
		{
			pointerDown = false
			pointerReleasedPending = true
		}
	}

	// ---- quadro e passo ------------------------------------------------------------

	//Primeiro passo do quadro: congela o estado com as bordas
	public func beginFrame()
	{
		let visibleHeld = held.subtracting(suppressed)
		snapshot = SGInputSnapshot(down: visibleHeld,
		                           justPressed: pressedPending.subtracting(suppressed),
		                           justReleased: releasedPending,
		                           axes: axes,
		                           pointer: SGPointerState(position: pointerPosition, isDown: pointerDown,
		                                                   justPressed: pointerPressedPending,
		                                                   justReleased: pointerReleasedPending))
		snapshot.text = textPending
		textPending = ""
		pressedPending.removeAll()
		releasedPending.removeAll()
		pointerPressedPending = false
		pointerReleasedPending = false
	}

	//Passos seguintes do mesmo quadro: mesmo estado, sem bordas
	public func beginStep()
	{
		snapshot = snapshot.withoutEdges
	}

	//Teclas ainda pressionadas ao entrar numa cena ficam invisiveis ate soltar
	public func suppressHeldKeys()
	{
		suppressed = held
		textPending = ""
		pressedPending.removeAll()
		pointerPressedPending = false
	}

	public func reset()
	{
		held.removeAll()
		pressedPending.removeAll()
		releasedPending.removeAll()
		suppressed.removeAll()
		axes.removeAll()
		textPending = ""
		pointerDown = false
		pointerPressedPending = false
		pointerReleasedPending = false
		snapshot = .empty
	}
}

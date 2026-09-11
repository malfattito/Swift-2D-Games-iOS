/***********************************************************************
*Name: SGInputMap
*Description: logical actions ("fire", "moveLeft") bound to keys and to
*             signed axes. A scene asks the map, never the keys: the same
*             game plays with D-pad, stick, tilt, keyboard or on-screen
*             buttons. strength() is 1 for a held key or the axis reading
*             past its threshold; horizontal()/vertical() combine the four
*             move actions into a stick in [-1, 1].
*Author: Silvano Malfatti
************************************************************************/

import Foundation

public struct SGInputAction: Hashable, ExpressibleByStringLiteral, CustomStringConvertible
{
	public let name: String

	public init(_ name: String) { self.name = name }
	public init(stringLiteral value: String) { name = value }
	public var description: String { return name }

	public static let moveLeft: SGInputAction = "moveLeft"
	public static let moveRight: SGInputAction = "moveRight"
	public static let moveUp: SGInputAction = "moveUp"
	public static let moveDown: SGInputAction = "moveDown"
	public static let fire: SGInputAction = "fire"
	public static let confirm: SGInputAction = "confirm"
	public static let back: SGInputAction = "back"
	public static let pause: SGInputAction = "pause"
}

public struct SGAxisBinding: Equatable
{
	public let axis: SGInputAxis
	//+1: a acao vale quando o eixo e positivo; -1: quando e negativo
	public let sign: Double

	public init(_ axis: SGInputAxis, sign: Double)
	{
		self.axis = axis
		self.sign = sign
	}
}

public final class SGInputMap
{
	private var keys: [SGInputAction: Set<SGInputKey>] = [:]
	private var axes: [SGInputAction: [SGAxisBinding]] = [:]

	//Abaixo disto um eixo nao conta como "pressionado"
	public var axisThreshold = 0.5

	public init() {}

	// ---- ligacoes ---------------------------------------------------------------

	public func bind(_ action: SGInputAction, _ key: SGInputKey)
	{
		keys[action, default: []].insert(key)
	}

	public func bind(_ action: SGInputAction, _ list: [SGInputKey])
	{
		for key in list { bind(action, key) }
	}

	public func bindAxis(_ action: SGInputAction, _ axis: SGInputAxis, sign: Double)
	{
		axes[action, default: []].append(SGAxisBinding(axis, sign: sign))
	}

	public func unbind(_ action: SGInputAction)
	{
		keys[action] = nil
		axes[action] = nil
	}

	public func keys(for action: SGInputAction) -> Set<SGInputKey>
	{
		return keys[action] ?? []
	}

	//Teclado, controle, remoto e botoes virtuais nas mesmas acoes
	public static func standard() -> SGInputMap
	{
		let map = SGInputMap()
		map.bind(.moveLeft, [.dpadLeft, .arrowLeft, .keyA])
		map.bind(.moveRight, [.dpadRight, .arrowRight, .keyD])
		map.bind(.moveUp, [.dpadUp, .arrowUp, .keyW])
		map.bind(.moveDown, [.dpadDown, .arrowDown, .keyS])
		map.bind(.fire, [.buttonA, .space, .virtual1, .rightTrigger])
		map.bind(.confirm, [.buttonA, .enter, .space, .select, .virtual1])
		map.bind(.back, [.buttonB, .escape, .back, .virtual2])
		map.bind(.pause, [.menu, .options, .playPause])
		map.bindAxis(.moveLeft, .leftX, sign: -1)
		map.bindAxis(.moveRight, .leftX, sign: 1)
		map.bindAxis(.moveUp, .leftY, sign: -1)
		map.bindAxis(.moveDown, .leftY, sign: 1)
		return map
	}

	//A inclinacao do aparelho tambem move
	public func bindTilt()
	{
		bindAxis(.moveLeft, .tiltX, sign: -1)
		bindAxis(.moveRight, .tiltX, sign: 1)
		bindAxis(.moveUp, .tiltY, sign: -1)
		bindAxis(.moveDown, .tiltY, sign: 1)
	}

	// ---- leitura --------------------------------------------------------------------

	//Quanto a acao esta acionada, em [0, 1]: 1 por tecla, ou a leitura do eixo
	public func strength(_ action: SGInputAction, _ snapshot: SGInputSnapshot) -> Double
	{
		var best = 0.0
		for key in keys[action] ?? [] where snapshot.isDown(key)
		{
			return 1
		}
		for binding in axes[action] ?? []
		{
			let value = snapshot.axis(binding.axis) * binding.sign
			if value > best { best = min(1, value) }
		}
		return best
	}

	public func isDown(_ action: SGInputAction, _ snapshot: SGInputSnapshot) -> Bool
	{
		for key in keys[action] ?? [] where snapshot.isDown(key)
		{
			return true
		}
		for binding in axes[action] ?? [] where snapshot.axis(binding.axis) * binding.sign >= axisThreshold
		{
			return true
		}
		return false
	}

	public func justPressed(_ action: SGInputAction, _ snapshot: SGInputSnapshot) -> Bool
	{
		for key in keys[action] ?? [] where snapshot.wasPressed(key)
		{
			return true
		}
		return false
	}

	public func justReleased(_ action: SGInputAction, _ snapshot: SGInputSnapshot) -> Bool
	{
		for key in keys[action] ?? [] where snapshot.wasReleased(key)
		{
			return true
		}
		return false
	}

	//Direita menos esquerda, em [-1, 1]
	public func horizontal(_ snapshot: SGInputSnapshot) -> Double
	{
		return strength(.moveRight, snapshot) - strength(.moveLeft, snapshot)
	}

	//Baixo menos cima, em [-1, 1] (y cresce para baixo)
	public func vertical(_ snapshot: SGInputSnapshot) -> Double
	{
		return strength(.moveDown, snapshot) - strength(.moveUp, snapshot)
	}
}

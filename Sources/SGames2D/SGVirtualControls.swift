/***********************************************************************
*Name: SGVirtualStick / SGVirtualButton
*Description: on-screen controls for touch devices, drawn in the HUD (design
*             units) and read from the multi-touch state. The stick claims
*             the finger that lands inside its base and writes an axis pair
*             into SGInputState while it is held; the button writes a key
*             while any finger is on it. Scenes never read them: the input
*             map does, through the same actions a physical controller uses.
*Author: Silvano Malfatti
************************************************************************/

import CoreGraphics
import Foundation

public final class SGVirtualStick: SGNode
{
	public var radius: Double
	public var knobRadius: Double
	public var axisX: SGInputAxis
	public var axisY: SGInputAxis
	public var deadZone = 0.1
	public var basePaint = SGPaint.fill(SGColor(red: 1, green: 1, blue: 1, alpha: 0.15))
	public var ringPaint = SGPaint.stroke(SGColor(red: 1, green: 1, blue: 1, alpha: 0.5), width: 3)
	public var knobPaint = SGPaint.fill(SGColor(red: 1, green: 1, blue: 1, alpha: 0.6))

	public private(set) var value = SGVector2D.zero
	public private(set) var activeTouch: Int?
	private var knobOffset = SGVector2D.zero

	public init(radius: Double = 120, knobRadius: Double = 50, axisX: SGInputAxis = .leftX, axisY: SGInputAxis = .leftY)
	{
		self.radius = radius
		self.knobRadius = knobRadius
		self.axisX = axisX
		self.axisY = axisY
		super.init(name: "virtualStick")
	}

	public var isActive: Bool { return activeTouch != nil }

	//Um passo: acompanha o dedo e escreve os eixos
	public func update(_ touch: SGTouchScreen, _ input: SGInputState)
	{
		let center = position

		if let id = activeTouch
		{
			if let t = touch.touch(id)
			{
				knobOffset = clamp(t.position - center)
			}
			else
			{
				activeTouch = nil
				knobOffset = .zero
			}
		}

		if activeTouch == nil
		{
			//O primeiro dedo que pousa dentro da base e reivindicado
			for t in touch.touches where (t.startPosition - center).length <= radius
			{
				activeTouch = t.id
				knobOffset = clamp(t.position - center)
				break
			}
		}

		let v = knobOffset / radius
		value = v.length <= deadZone ? .zero : v
		input.onAxis(axisX, value.x)
		input.onAxis(axisY, value.y)
	}

	private func clamp(_ offset: SGVector2D) -> SGVector2D
	{
		let len = offset.length
		return len > radius ? offset * (radius / len) : offset
	}

	public override func onRender(_ renderer: SGRenderer)
	{
		renderer.drawCircle(center: .zero, radius: radius, basePaint)
		renderer.drawCircle(center: .zero, radius: radius, ringPaint)
		renderer.drawCircle(center: knobOffset, radius: knobRadius, knobPaint)
	}
}

public final class SGVirtualButton: SGNode
{
	public var radius: Double
	public var key: SGInputKey
	public var label: String?
	public var paint = SGPaint.fill(SGColor(red: 1, green: 1, blue: 1, alpha: 0.2))
	public var pressedPaint = SGPaint.fill(SGColor(red: 1, green: 1, blue: 1, alpha: 0.5))
	public var labelStyle = SGTextStyle(fontSize: 36, color: SGColor(red: 1, green: 1, blue: 1, alpha: 0.8), bold: true, align: .center)

	public private(set) var isPressed = false

	public init(radius: Double = 80, key: SGInputKey = .virtual1, label: String? = nil)
	{
		self.radius = radius
		self.key = key
		self.label = label
		super.init(name: "virtualButton")
	}

	public func contains(_ point: SGVector2D) -> Bool
	{
		return (point - position).length <= radius
	}

	public func update(_ touch: SGTouchScreen, _ input: SGInputState)
	{
		isPressed = touch.touches.contains { contains($0.position) }
		input.setKey(key, down: isPressed)
	}

	public override func onRender(_ renderer: SGRenderer)
	{
		renderer.drawCircle(center: .zero, radius: radius, isPressed ? pressedPaint : paint)
		if let label = label
		{
			let h = renderer.measureText(label, style: labelStyle).y
			renderer.drawText(label, at: SGVector2D(0, -h / 2), style: labelStyle)
		}
	}
}

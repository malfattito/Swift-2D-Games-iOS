/***********************************************************************
*Name: SGGameControllerDriver
*Description: physical controllers (MFi, PlayStation, Xbox, the Siri
*             Remote) through GameController.framework. Polled once per
*             frame as an SGInputSource: buttons become keys, sticks and
*             triggers become axes, with a dead zone on the sticks. Reports
*             the capabilities so menus can prefer focus navigation.
*Author: Silvano Malfatti
************************************************************************/

import Foundation
import SGames2D
#if os(iOS) || os(tvOS) || os(macOS)
import GameController
#endif

public final class SGGameControllerDriver: SGInputSource
{
	public var deadZone = 0.15
	public private(set) var isConnected = false

	#if os(iOS) || os(tvOS) || os(macOS)
	private var observers: [NSObjectProtocol] = []
	#endif

	public init()
	{
		#if os(iOS) || os(tvOS) || os(macOS)
		let center = NotificationCenter.default
		observers = [
			center.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] _ in self?.refresh() },
			center.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { [weak self] _ in self?.refresh() }
		]
		refresh()
		#endif
	}

	deinit
	{
		#if os(iOS) || os(tvOS) || os(macOS)
		for o in observers { NotificationCenter.default.removeObserver(o) }
		#endif
	}

	private func refresh()
	{
		#if os(iOS) || os(tvOS) || os(macOS)
		isConnected = !GCController.controllers().isEmpty
		#endif
	}

	public func poll(into input: SGInputState)
	{
		#if os(iOS) || os(tvOS) || os(macOS)
		guard let controller = GCController.current ?? GCController.controllers().first else
		{
			if isConnected
			{
				isConnected = false
				input.capabilities.hasGamepad = false
				input.capabilities.hasAnalogSticks = false
			}
			return
		}

		isConnected = true
		input.capabilities.hasGamepad = true

		if let pad = controller.extendedGamepad
		{
			input.capabilities.hasAnalogSticks = true
			pollExtended(pad, input)
		}
		else if let micro = controller.microGamepad
		{
			input.capabilities.hasAnalogSticks = false
			pollMicro(micro, input)
		}
		#endif
	}

	#if os(iOS) || os(tvOS) || os(macOS)
	private func axis(_ value: Float) -> Double
	{
		let v = Double(value)
		return abs(v) < deadZone ? 0 : v
	}

	private func pollExtended(_ pad: GCExtendedGamepad, _ input: SGInputState)
	{
		input.setKey(.buttonA, down: pad.buttonA.isPressed)
		input.setKey(.buttonB, down: pad.buttonB.isPressed)
		input.setKey(.buttonX, down: pad.buttonX.isPressed)
		input.setKey(.buttonY, down: pad.buttonY.isPressed)
		input.setKey(.dpadUp, down: pad.dpad.up.isPressed)
		input.setKey(.dpadDown, down: pad.dpad.down.isPressed)
		input.setKey(.dpadLeft, down: pad.dpad.left.isPressed)
		input.setKey(.dpadRight, down: pad.dpad.right.isPressed)
		input.setKey(.leftShoulder, down: pad.leftShoulder.isPressed)
		input.setKey(.rightShoulder, down: pad.rightShoulder.isPressed)
		input.setKey(.leftTrigger, down: pad.leftTrigger.isPressed)
		input.setKey(.rightTrigger, down: pad.rightTrigger.isPressed)
		input.setKey(.menu, down: pad.buttonMenu.isPressed)
		input.setKey(.options, down: pad.buttonOptions?.isPressed ?? false)
		input.setKey(.leftThumbstickButton, down: pad.leftThumbstickButton?.isPressed ?? false)
		input.setKey(.rightThumbstickButton, down: pad.rightThumbstickButton?.isPressed ?? false)

		//O eixo y do stick cresce para cima no GameController; na tela, para baixo
		input.onAxis(.leftX, axis(pad.leftThumbstick.xAxis.value))
		input.onAxis(.leftY, -axis(pad.leftThumbstick.yAxis.value))
		input.onAxis(.rightX, axis(pad.rightThumbstick.xAxis.value))
		input.onAxis(.rightY, -axis(pad.rightThumbstick.yAxis.value))
		input.onAxis(.leftTrigger, Double(pad.leftTrigger.value))
		input.onAxis(.rightTrigger, Double(pad.rightTrigger.value))
	}

	private func pollMicro(_ pad: GCMicroGamepad, _ input: SGInputState)
	{
		input.setKey(.buttonA, down: pad.buttonA.isPressed)
		input.setKey(.buttonX, down: pad.buttonX.isPressed)
		input.setKey(.menu, down: pad.buttonMenu.isPressed)
		input.setKey(.dpadUp, down: pad.dpad.up.isPressed)
		input.setKey(.dpadDown, down: pad.dpad.down.isPressed)
		input.setKey(.dpadLeft, down: pad.dpad.left.isPressed)
		input.setKey(.dpadRight, down: pad.dpad.right.isPressed)
	}
	#endif
}

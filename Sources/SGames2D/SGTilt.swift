/***********************************************************************
*Name: SGTilt / SGShakeDetector
*Description: the accelerometer as a game input. SGTilt turns gravity into
*             a stick in [-1, 1] (landscape: the device's y axis is the
*             screen's x), with sensitivity, dead zone, smoothing and a
*             neutral position the player can calibrate; as an SGInputSource
*             it writes the tiltX/tiltY axes every frame. SGShakeDetector
*             subtracts the estimated gravity and fires when the remaining
*             acceleration passes a threshold, with a cooldown.
*Author: Silvano Malfatti
************************************************************************/

import Foundation

public final class SGTilt: SGInputSource
{
	private let accelerometer: SGAccelerometer

	//g de inclinacao que vale 1.0 no eixo (0.5 g = tombar bem)
	public var sensitivity = 2.0
	public var deadZone = 0.05
	//0 = sem suavizacao; 0.5 = metade do valor novo por leitura
	public var smoothing = 0.0
	//Sinais que casam a orientacao (LandscapeLeft/Right) com a tela
	public var signX = -1.0
	public var signY = -1.0
	public var enabled = true

	private var neutral = SGVector2D.zero
	private var smoothed = SGVector2D.zero
	public private(set) var value = SGVector2D.zero

	public init(accelerometer: SGAccelerometer)
	{
		self.accelerometer = accelerometer
	}

	//A leitura crua em paisagem: x da tela = y do aparelho, y da tela = x
	private var raw: SGVector2D
	{
		return SGVector2D(accelerometer.getY() * signX, accelerometer.getX() * signY)
	}

	//A posicao atual passa a ser o "parado"
	public func calibrate()
	{
		neutral = raw
	}

	public func resetCalibration()
	{
		neutral = .zero
	}

	//Atualiza o valor a partir do acelerometro e o escreve nos eixos
	public func poll(into input: SGInputState)
	{
		guard enabled else { return }
		update()
		input.onAxis(.tiltX, value.x)
		input.onAxis(.tiltY, value.y)
		input.capabilities.hasTilt = true
	}

	public func update()
	{
		var v = raw - neutral
		v = SGVector2D(shape(v.x), shape(v.y))

		if smoothing > 0
		{
			smoothed = smoothed.lerp(v, 1 - min(1, max(0, smoothing)))
			value = smoothed
		}
		else
		{
			value = v
		}
	}

	private func shape(_ g: Double) -> Double
	{
		if abs(g) <= deadZone { return 0 }
		let beyond = (abs(g) - deadZone) * sensitivity
		return min(1, beyond) * (g < 0 ? -1 : 1)
	}
}

public final class SGShakeDetector
{
	private let accelerometer: SGAccelerometer

	//Aceleracao alem da gravidade (em g) que conta como sacudida
	public var threshold = 1.2
	public var cooldown = 0.5
	//Quanto da leitura nova entra na estimativa de gravidade por passo
	public var gravityFilter = 0.1

	private struct Gravity
	{
		var x: Double, y: Double, z: Double
	}

	private var gravity: Gravity?
	private var sinceLast = 1e9
	public private(set) var shakeCount = 0
	public var onShake: (() -> Void)?

	public init(accelerometer: SGAccelerometer)
	{
		self.accelerometer = accelerometer
	}

	//Um passo; devolve true no passo em que uma sacudida e detectada
	@discardableResult
	public func update(_ dt: TimeInterval) -> Bool
	{
		let x = accelerometer.getX()
		let y = accelerometer.getY()
		let z = accelerometer.getZ()

		guard let g = gravity else
		{
			gravity = Gravity(x: x, y: y, z: z)
			return false
		}

		let k = gravityFilter
		let estimated = Gravity(x: g.x + (x - g.x) * k, y: g.y + (y - g.y) * k, z: g.z + (z - g.z) * k)
		gravity = estimated

		sinceLast += dt
		let dx = x - estimated.x, dy = y - estimated.y, dz = z - estimated.z
		let magnitude = (dx * dx + dy * dy + dz * dz).squareRoot()

		if magnitude >= threshold && sinceLast >= cooldown
		{
			sinceLast = 0
			shakeCount += 1
			onShake?()
			return true
		}
		return false
	}
}

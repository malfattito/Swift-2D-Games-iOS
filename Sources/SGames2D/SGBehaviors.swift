/***********************************************************************
*Name: SGParallaxBehavior / SGPatrolBehavior
*Description: two ready behaviours. Parallax makes its node scroll
*             slower (or faster) than the camera, the depth effect of
*             side scrollers. Patrol walks its node back and forth
*             between two x positions, turning a sprite to face the way
*             it walks. Ported from the Dart engine.
*Author: Silvano Malfatti
************************************************************************/

import Foundation

public final class SGParallaxBehavior: SGBehavior
{
	private let camera: SGCamera

	//Velocidade por eixo em relacao ao mundo: 0 gruda na camera (um ceu que
	//nunca anda), 1 anda com o mundo (sem efeito), 0.5 anda pela metade
	public var factor: SGVector2D
	//Posicao do no com a camera na origem
	public var offset: SGVector2D

	public init(camera: SGCamera, factor: SGVector2D = SGVector2D(0.5, 1), offset: SGVector2D = .zero)
	{
		self.camera = camera
		self.factor = factor
		self.offset = offset
	}

	public override func update(_ dt: TimeInterval)
	{
		//Em camera * (1 - f), o no visto pela camera desliza a f
		owner?.position = SGVector2D(offset.x + camera.position.x * (1 - factor.x),
		                             offset.y + camera.position.y * (1 - factor.y))
	}
}

public final class SGPatrolBehavior: SGBehavior
{
	public var minX: Double
	public var maxX: Double
	//Unidades por segundo
	public var speed: Double
	//Segundos parado em cada ponta antes de voltar
	public var pauseAtEnds: TimeInterval
	//A arte olha para a direita quando nao espelhada
	public let facesRight: Bool
	public var onTurn: ((Int) -> Void)?

	//1 andando para a direita, -1 para a esquerda
	public private(set) var direction: Int
	private var waiting: TimeInterval = 0

	public init(minX: Double, maxX: Double, speed: Double, facesRight: Bool = true,
	            startsMovingRight: Bool = true, pauseAtEnds: TimeInterval = 0)
	{
		self.minX = minX
		self.maxX = maxX
		self.speed = speed
		self.facesRight = facesRight
		self.pauseAtEnds = pauseAtEnds
		direction = startsMovingRight ? 1 : -1
	}

	public var isPaused: Bool { return waiting > 0 }

	public override func onAttach(_ node: SGNode)
	{
		applyFacing()
	}

	public override func update(_ dt: TimeInterval)
	{
		guard let node = owner else { return }

		if waiting > 0
		{
			waiting -= dt
			return
		}

		let x = node.position.x + Double(direction) * speed * dt
		node.position.x = min(maxX, max(minX, x))

		if direction > 0 ? x >= maxX : x <= minX
		{
			turn()
		}
	}

	private func turn()
	{
		direction = -direction
		waiting = pauseAtEnds
		applyFacing()
		onTurn?(direction)
	}

	private func applyFacing()
	{
		(owner as? SGSprite)?.setMirror(facesRight ? direction < 0 : direction > 0)
	}
}

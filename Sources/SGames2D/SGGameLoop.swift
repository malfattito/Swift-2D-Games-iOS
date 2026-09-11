/***********************************************************************
*Name: SGGameLoop
*Description: fixed-step accumulator. The host hands in the real time that
*             passed since the last frame; the loop turns it into zero or
*             more logic steps of exactly fixedDeltaTime, never more than
*             maxUpdatesPerFrame (a hitch or a debugger pause does not
*             become a burst of catch-up steps). What is left over is
*             carried to the next frame; alpha is that remainder as a
*             fraction of a step, for render interpolation later (Fase 4).
*             The logic therefore runs the same number of steps per second
*             on a 30, 60 or 120 Hz display.
*Author: Silvano Malfatti
************************************************************************/

import Foundation

public final class SGGameLoop
{
	//Tamanho do passo logico, em segundos. Mudar zera o acumulador.
	public var fixedDeltaTime: TimeInterval
	{
		didSet
		{
			fixedDeltaTime = max(1.0 / 1000.0, fixedDeltaTime)
			accumulator = 0
		}
	}

	//Teto de passos num unico quadro
	public var maxUpdatesPerFrame = 5

	public private(set) var accumulator: TimeInterval = 0
	public private(set) var totalSteps = 0

	//Fracao de passo ja acumulada e ainda nao simulada, em [0, 1)
	public var alpha: Double
	{
		return min(1, max(0, accumulator / fixedDeltaTime))
	}

	public init(fixedDeltaTime: TimeInterval = 1.0 / 60.0)
	{
		self.fixedDeltaTime = max(1.0 / 1000.0, fixedDeltaTime)
	}

	/***********************************************************
	*Name: advance
	*Description: adds the frame time and runs `step` once per whole fixed
	*             step that fits, up to the cap. If `step` returns false (the
	*             scene switched) the remaining time of this frame is
	*             dropped, so the new scene starts on a clean slate.
	*Parameters: TimeInterval, () -> Bool
	*Return: Int (steps run)
	************************************************************/
	@discardableResult
	public func advance(_ frameDelta: TimeInterval, _ step: () -> Bool) -> Int
	{
		accumulator += max(0, frameDelta)

		var steps = 0
		while accumulator >= fixedDeltaTime && steps < maxUpdatesPerFrame
		{
			accumulator -= fixedDeltaTime
			steps += 1
			totalSteps += 1

			if !step()
			{
				accumulator = 0
				return steps
			}
		}

		//Estourou o teto: o tempo excedente e descartado em vez de virar
		//uma avalanche de passos no quadro seguinte
		if accumulator >= fixedDeltaTime
		{
			accumulator = 0
		}

		return steps
	}

	public func reset()
	{
		accumulator = 0
	}
}

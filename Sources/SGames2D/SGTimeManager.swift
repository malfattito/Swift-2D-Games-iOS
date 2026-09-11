/***********************************************************************
*Name: SGTimeManager
*Description: game time as the scenes read it. Since Fase 2 the engine runs
*             fixed steps, so the "frame time" the timers accumulate is the
*             fixed step (times timeScale), set by the engine at the start
*             of each step; nothing here reads the wall clock any more.
*             Kept as a static facade because SGTimer and SGAnimation, used
*             everywhere in the scenes, read it directly; Fase 4 moves them
*             to explicit dt.
*Author: Silvano Malfatti
************************************************************************/

import Foundation

public enum SGTimeManager
{
	//dt do passo corrente, em milissegundos (Double: 1/60 s sao 16,67 ms; um
	//Int64 truncado a 16 faria os temporizadores atrasarem 4% por segundo)
	private static var currentFrameTime: Double = 0

	//Passo fixo do motor, em segundos (o motor escreve; as cenas leem)
	public internal(set) static var fixedDeltaTime: TimeInterval = 1.0 / 60.0

	//Camera lenta / acelerado: escala o dt visto pelos temporizadores
	public static var timeScale: Double = 1.0

	//Tempo de jogo acumulado (soma dos passos ja escalados), passos e quadros
	public private(set) static var elapsed: TimeInterval = 0
	public private(set) static var stepCount = 0
	public private(set) static var frameCount = 0

	//dt do passo em ms inteiros (API herdada do JGames2D)
	public static func getCurrentFrameTime() -> Int64
	{
		return Int64(currentFrameTime)
	}

	//dt do passo em ms com fracao: e o que SGTimer e SGAnimation acumulam
	public static func getCurrentFrameMilliseconds() -> Double
	{
		return currentFrameTime
	}

	//dt do passo em segundos
	public static func getDeltaTime() -> TimeInterval
	{
		return currentFrameTime / 1000.0
	}

	/***********************************************************
	*Name: beginStep
	*Description: called by the engine at the start of each fixed step
	*Parameters: TimeInterval (the step, in seconds)
	*Return: none
	************************************************************/
	static func beginStep(_ step: TimeInterval)
	{
		currentFrameTime = step * 1000.0 * timeScale
		elapsed += step * timeScale
		stepCount += 1
	}

	static func beginFrame()
	{
		frameCount += 1
	}

	public static func restart()
	{
		currentFrameTime = 0
		elapsed = 0
		stepCount = 0
		frameCount = 0
	}

	//Para os testes: fixa o dt do passo sem passar pelo motor
	static func setCurrentFrameTime(_ milliseconds: Int64)
	{
		currentFrameTime = Double(milliseconds)
	}
}

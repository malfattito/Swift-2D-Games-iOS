/***********************************************************************
*Name: SGScheduler
*Description: runs closures after a delay or at an interval, in game time
*             (advanced by the engine once per fixed step). A task cancelled
*             from inside its own callback stops even while catching up.
*             Every SGLevel owns one; it is cleared when the scene is freed.
*Author: Silvano Malfatti
************************************************************************/

import Foundation

public final class SGScheduledTask
{
	fileprivate var remaining: TimeInterval
	fileprivate let interval: TimeInterval?
	fileprivate let action: () -> Void
	public private(set) var isCancelled = false

	fileprivate init(delay: TimeInterval, interval: TimeInterval?, action: @escaping () -> Void)
	{
		remaining = max(0, delay)
		self.interval = interval
		self.action = action
	}

	public func cancel()
	{
		isCancelled = true
	}
}

public final class SGScheduler
{
	private var tasks: [SGScheduledTask] = []

	//Tolerancia para o erro acumulado de ponto flutuante: quatro somas de
	//0,1 s nao fecham exatamente 0,4 s e nao devem atrasar a tarefa um passo
	private let epsilon: TimeInterval = 1e-9

	public init() {}

	public var count: Int { return tasks.count }

	//Executa uma vez, daqui a `seconds` de tempo de jogo
	@discardableResult
	public func after(_ seconds: TimeInterval, _ action: @escaping () -> Void) -> SGScheduledTask
	{
		let task = SGScheduledTask(delay: seconds, interval: nil, action: action)
		tasks.append(task)
		return task
	}

	//Executa a cada `seconds`, a partir de `seconds` (ou de `delay`, se dado)
	@discardableResult
	public func every(_ seconds: TimeInterval, delay: TimeInterval? = nil,
	                  _ action: @escaping () -> Void) -> SGScheduledTask
	{
		let interval = max(1.0 / 1000.0, seconds)
		let task = SGScheduledTask(delay: delay ?? interval, interval: interval, action: action)
		tasks.append(task)
		return task
	}

	/***********************************************************
	*Name: update
	*Description: advances every task by dt and fires the ones that are due.
	*             A repeating task fires as many times as fit in dt (catch
	*             up), stopping if it cancels itself.
	*Parameters: TimeInterval
	*Return: none
	************************************************************/
	public func update(_ dt: TimeInterval)
	{
		//Laco indexado: tarefas agendadas de dentro de um callback entram no
		//fim e so correm a partir do proximo update
		let count = tasks.count
		var index = 0
		while index < count
		{
			let task = tasks[index]
			index += 1

			if task.isCancelled { continue }

			task.remaining -= dt

			while task.remaining <= epsilon && !task.isCancelled
			{
				task.action()

				if let interval = task.interval
				{
					task.remaining += interval
				}
				else
				{
					task.cancel()
				}
			}
		}

		tasks.removeAll { $0.isCancelled }
	}

	public func cancelAll()
	{
		for task in tasks { task.cancel() }
		tasks.removeAll()
	}
}

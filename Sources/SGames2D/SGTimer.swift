/***********************************************************************
*Name: SGTimer
*Description: This class represents a lapse of time
*Author: Silvano Malfatti
*Date: 01/05/20
************************************************************************/

// Temporizador de contagem regressiva alimentado pelo SGTimeManager. Classe
// (referencia), como no Java: uma cena guarda o timer e chama update() a cada
// quadro.
public final class SGTimer
{
	//Class attributes
	private var endTime: Int64
	//Acumulado em ms com fracao: o passo fixo de 1/60 s sao 16,67 ms
	private var currentTime: Double

	/***********************************************************
	*Name: SGTimer
	*Description: constructors
	*Parameters: Int64
	*Return: None
	************************************************************/
	public init(_ interval: Int64 = 1000)
	{
		currentTime = 0
		endTime = interval
	}

	/*******************************************
	* Name: update()
	* Description: performs a update on timer according the last frame time
	* Parameters: none
	* Returns: none
	******************************************/
	public func update()
	{
		currentTime += SGTimeManager.getCurrentFrameMilliseconds()
	}

	/*******************************************
	* Name: isTimeEnded()
	* Description: used to test if time is ended
	* Parameters: none
	* Returns: Bool
	******************************************/
	public func isTimeEnded() -> Bool
	{
		return currentTime >= Double(endTime)
	}

	/*******************************************
	* Name: restart()
	* Description: restart timer keeping the previous interval
	* Parameters: none
	* Returns: none
	******************************************/
	public func restart()
	{
		currentTime = 0
	}

	/*******************************************
	* Name: consume()
	* Description: discounts one interval from the elapsed time, keeping the
	*              remainder. Use instead of restart() to avoid drift.
	* Parameters: none
	* Returns: none
	******************************************/
	public func consume()
	{
		if endTime <= 0
		{
			currentTime = 0
			return
		}

		currentTime -= Double(endTime)

		if currentTime < 0
		{
			currentTime = 0
		}
	}

	/*******************************************
	* Name: restart()
	* Description: restart timer with a new interval
	* Parameters: Int64
	* Returns: none
	******************************************/
	public func restart(_ newTime: Int64)
	{
		currentTime = 0
		endTime = newTime
	}

	public func getCurrentTime() -> Int64 { return Int64(currentTime) }

	//Fracao decorrida do intervalo, em [0, 1]
	public func getProgress() -> Double
	{
		guard endTime > 0 else { return 1 }
		return min(1, max(0, currentTime / Double(endTime)))
	}
	public func getEndTime() -> Int64 { return endTime }
}

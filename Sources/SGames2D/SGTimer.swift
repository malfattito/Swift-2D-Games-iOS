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
	private var currentTime: Int64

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
		currentTime += SGTimeManager.getCurrentFrameTime()
	}

	/*******************************************
	* Name: isTimeEnded()
	* Description: used to test if time is ended
	* Parameters: none
	* Returns: Bool
	******************************************/
	public func isTimeEnded() -> Bool
	{
		return currentTime >= endTime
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

		currentTime -= endTime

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

	public func getCurrentTime() -> Int64 { return currentTime }
	public func getEndTime() -> Int64 { return endTime }
}

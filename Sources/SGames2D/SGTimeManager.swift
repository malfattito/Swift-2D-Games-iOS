/***********************************************************************
*Name: SGTimeManager
*Description: Singleton class that controls and updates all time objects
*Author: Silvano Malfatti
*Date: 01/05/20
************************************************************************/

import Foundation

// Relogio por quadro. Em vez de System.nanoTime() do Java, usa o relogio
// monotonico do sistema (DispatchTime), que tambem nao sofre com ajustes do
// relogio de parede.
public enum SGTimeManager
{
	//Class attributes
	private static var lastFrameTime: UInt64 = DispatchTime.now().uptimeNanoseconds
	private static var currentFrameTime: Int64 = 0
	private static let MAX_INTERVAL: Int64 = 250

	/*******************************************
	* Name: getCurrentFrameTime()
	* Description: returns the current frame time in milliseconds
	* Parameters: none
	* Returns: Int64
	******************************************/
	public static func getCurrentFrameTime() -> Int64
	{
		return currentFrameTime
	}

	//Para os testes: fixa o dt do quadro sem depender do relogio real
	static func setCurrentFrameTime(_ milliseconds: Int64)
	{
		currentFrameTime = milliseconds
		lastFrameTime = DispatchTime.now().uptimeNanoseconds
	}

	/*******************************************
	* Name: restart()
	* Description: restart the last frame time
	* Parameters: none
	* Returns: none
	******************************************/
	public static func restart()
	{
		lastFrameTime = DispatchTime.now().uptimeNanoseconds
		currentFrameTime = 0
	}

	/*******************************************
	* Name: update()
	* Description: handle time events
	* Parameters: none
	* Returns: none
	******************************************/
	public static func update()
	{
		let currentTime = DispatchTime.now().uptimeNanoseconds

		currentFrameTime = Int64((currentTime &- lastFrameTime) / 1_000_000)
		lastFrameTime = currentTime

		//Limita o salto apos uma pausa longa (janela minimizada, breakpoint)
		//para que os temporizadores nao avancem varios segundos de uma vez
		if currentFrameTime > MAX_INTERVAL
		{
			currentFrameTime = MAX_INTERVAL
		}
		else if currentFrameTime < 0
		{
			currentFrameTime = 0
		}
	}
}

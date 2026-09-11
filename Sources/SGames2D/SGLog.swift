/***********************************************************************
*Name: SGLog
*Description: engine log. Goes to the unified logging system (os.Logger, read
*             with Console.app or `log stream`) and to stderr, so it shows in
*             the Xcode console and in a terminal run. Nothing is written to
*             disk: the old file next to the executable is not writable on iOS.
*Author: Silvano Malfatti
************************************************************************/

import Foundation
import os

public enum SGLog
{
	private static let logger = Logger(subsystem: "br.com.malfatti.sgames2d", category: "engine")

	public static func info(_ message: String)
	{
		logger.info("\(message, privacy: .public)")
		echo("[info] " + message)
	}

	public static func warning(_ message: String)
	{
		logger.warning("\(message, privacy: .public)")
		echo("[aviso] " + message)
	}

	public static func error(_ message: String)
	{
		logger.error("\(message, privacy: .public)")
		echo("[erro] " + message)
	}

	//Compatibilidade com o nome herdado do JGames2D
	public static func writeLog(_ message: String)
	{
		info(message)
	}

	private static func echo(_ line: String)
	{
		FileHandle.standardError.write(Data((line + "\n").utf8))
	}
}

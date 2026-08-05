/***********************************************************************
*Name: SGLog
*Description: minimal logging to stderr and a log file
*Author: Silvano Malfatti
*Date: 01/05/20
************************************************************************/

import Foundation

public enum SGLog
{
	//Arquivo de log ao lado do executavel, criado na primeira escrita
	private static let fileURL = URL(fileURLWithPath: "sgames2d.log")
	private static let lock = NSLock()

	/***********************************************************
	*Name: writeLog
	*Description: appends a line to stderr and to the log file
	*Parameters: String
	*Return: none
	************************************************************/
	public static func writeLog(_ message: String)
	{
		let line = message.hasSuffix("\n") ? message : message + "\n"

		FileHandle.standardError.write(Data(line.utf8))

		lock.lock()
		defer { lock.unlock() }

		if let handle = try? FileHandle(forWritingTo: fileURL)
		{
			handle.seekToEndOfFile()
			handle.write(Data(line.utf8))
			try? handle.close()
		}
		else
		{
			try? line.data(using: .utf8)?.write(to: fileURL)
		}
	}
}

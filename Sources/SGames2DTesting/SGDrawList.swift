/***********************************************************************
*Name: SGDrawList
*Description: a recording as text, one call per line, indented by push
*             depth; and the first line where two lists differ. The same
*             functions as draw_list.dart, so a golden written by either
*             engine reads in the other.
*Author: Silvano Malfatti
************************************************************************/

import Foundation

public enum SGDrawList
{
	public static func serialize(_ renderer: SGRecordingRenderer, drawingOnly: Bool = false) -> String
	{
		return serialize(renderer.calls, drawingOnly: drawingOnly)
	}

	public static func serialize(_ calls: [SGDrawCall], drawingOnly: Bool = false) -> String
	{
		var text = ""
		var depth = 0

		for call in calls
		{
			if call.kind == .pop
			{
				depth = depth > 0 ? depth - 1 : 0
			}

			if !drawingOnly || call.isDrawing
			{
				text += String(repeating: "  ", count: depth)
				text += call.description
				text += "\n"
			}

			if call.kind.isPush
			{
				depth += 1
			}
		}

		return text
	}

	//nil quando iguais; senao a primeira linha diferente, como o Dart descreve
	public static func describeDifference(expected: String, actual: String) -> String?
	{
		let e = lines(expected)
		let a = lines(actual)
		let n = min(e.count, a.count)

		for i in 0 ..< n where e[i] != a[i]
		{
			return "line \(i + 1) differs\n  expected: \(e[i])\n  actual:   \(a[i])"
		}

		if e.count != a.count
		{
			let extra = e.count > a.count ? "expected" : "actual"
			let list = e.count > a.count ? e : a
			return "line \(n + 1): only in \(extra) (\(list.count - n) more line(s))\n  \(extra): \(list[n])"
		}

		return nil
	}

	private static func lines(_ text: String) -> [String]
	{
		var result = text.components(separatedBy: "\n").map
		{
			line -> String in
			var l = line
			while l.hasSuffix(" ") || l.hasSuffix("\t") || l.hasSuffix("\r") { l.removeLast() }
			return l
		}
		while let last = result.last, last.isEmpty { result.removeLast() }
		return result
	}
}

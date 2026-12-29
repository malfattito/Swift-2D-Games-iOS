/***********************************************************************
*Name: SGDrawListFormat
*Description: the text form of every value in a draw list, byte for byte
*             the same as the Dart engine's draw_call.dart: numbers rounded
*             to three decimals without trailing zeros, vectors "(x, y)",
*             rectangles "[l t r b]", colours "#AARRGGBB", transforms
*             "[a b c d tx ty]" or "identity".
*Author: Silvano Malfatti
************************************************************************/

import CoreGraphics
import Foundation
import SGames2D

public enum SGDrawListFormat
{
	public static func number(_ value: Double) -> String
	{
		if value.isNaN { return "NaN" }
		if value.isInfinite { return value < 0 ? "-inf" : "inf" }

		let rounded = (value * 1000).rounded() / 1000
		if rounded == 0 { return "0" }

		if rounded == rounded.rounded(.towardZero) && abs(rounded) < 1e15
		{
			return String(Int64(rounded))
		}

		var text = String(format: "%.3f", rounded)
		while text.hasSuffix("0") { text.removeLast() }
		if text.hasSuffix(".") { text.removeLast() }
		return text
	}

	public static func vector(_ v: SGVector2D) -> String
	{
		return "(\(number(v.x)), \(number(v.y)))"
	}

	public static func rect(_ r: CGRect) -> String
	{
		if r == SGRect.largest { return "[largest]" }
		return "[\(number(Double(r.minX))) \(number(Double(r.minY))) \(number(Double(r.maxX))) \(number(Double(r.maxY)))]"
	}

	public static func color(_ c: SGColor) -> String
	{
		return String(format: "#%08X", c.argb)
	}

	public static func paint(_ p: SGPaint) -> String
	{
		return p.filled ? "fill(\(color(p.color)))" : "stroke(\(color(p.color)), \(number(p.strokeWidth)))"
	}

	public static func textStyle(_ s: SGTextStyle) -> String
	{
		var parts = [number(s.fontSize), color(s.color), s.align.rawValue]
		if s.bold { parts.append("bold") }
		if s.italic { parts.append("italic") }
		if let family = s.fontFamily { parts.append(family) }
		if s.letterSpacing != 0 { parts.append("spacing=\(number(s.letterSpacing))") }
		return "style(\(parts.joined(separator: " ")))"
	}

	public static func transform(_ m: CGAffineTransform) -> String
	{
		if m.isIdentity { return "identity" }
		return "[\(number(Double(m.a))) \(number(Double(m.b))) \(number(Double(m.c))) " +
		       "\(number(Double(m.d))) \(number(Double(m.tx))) \(number(Double(m.ty)))]"
	}

	public static func points(_ points: [SGVector2D]) -> String
	{
		return points.map(vector).joined(separator: " ")
	}
}

/***********************************************************************
*Name: SGText
*Description: CoreText behind the renderer: fonts resolved from an
*             SGTextStyle and CTLines cached per (text, style), so a HUD
*             that draws the same score every frame allocates nothing. The
*             cache is bounded; when full it is dropped whole.
*Author: Silvano Malfatti
************************************************************************/

import CoreGraphics
import CoreText
import Foundation

//Medidas de um texto na fonte do estilo
public struct SGTextMetrics
{
	public let width: Double
	public let ascent: Double
	public let descent: Double

	public var height: Double { return ascent + descent }
}

public enum SGText
{
	private static var fonts: [String: CTFont] = [:]
	private static var lines: [LineKey: CTLine] = [:]
	private static let maxLines = 256

	private struct LineKey: Hashable
	{
		let text: String
		let style: SGTextStyle
	}

	public static func font(for style: SGTextStyle) -> CTFont
	{
		let family = style.fontFamily ?? "Helvetica"
		let key = "\(family)|\(style.bold)|\(style.italic)|\(style.fontSize)"
		if let font = fonts[key]
		{
			return font
		}

		var traits: CTFontSymbolicTraits = []
		if style.bold { traits.insert(.traitBold) }
		if style.italic { traits.insert(.traitItalic) }

		let base = CTFontCreateWithName(family as CFString, CGFloat(style.fontSize), nil)
		let font = traits.isEmpty
			? base
			: (CTFontCreateCopyWithSymbolicTraits(base, CGFloat(style.fontSize), nil, traits, traits) ?? base)

		fonts[key] = font
		return font
	}

	public static func line(_ text: String, style: SGTextStyle) -> CTLine
	{
		let key = LineKey(text: text, style: style)
		if let line = lines[key]
		{
			return line
		}

		var attributes: [NSAttributedString.Key: Any] = [
			.init(kCTFontAttributeName as String): font(for: style),
			.init(kCTForegroundColorAttributeName as String): style.color.cgColor
		]
		if style.letterSpacing != 0
		{
			attributes[.init(kCTKernAttributeName as String)] = style.letterSpacing
		}
		let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))

		if lines.count >= maxLines
		{
			lines.removeAll(keepingCapacity: true)
		}
		lines[key] = line
		return line
	}

	//Largura, ascent e descent do texto na fonte do estilo
	public static func measure(_ text: String, style: SGTextStyle) -> SGTextMetrics
	{
		let font = font(for: style)
		let ascent = Double(CTFontGetAscent(font))
		let descent = Double(CTFontGetDescent(font))

		if text.isEmpty
		{
			return SGTextMetrics(width: 0, ascent: ascent, descent: descent)
		}

		let width = CTLineGetTypographicBounds(line(text, style: style), nil, nil, nil)
		return SGTextMetrics(width: width, ascent: ascent, descent: descent)
	}

	public static func clearCache()
	{
		fonts.removeAll()
		lines.removeAll()
	}
}

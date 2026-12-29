/***********************************************************************
*Name: SGPaint / SGTextStyle
*Description: how a shape is painted and how a text is set. Value types
*             passed to the renderer; the same fields the Dart PaintSpec and
*             TextStyleSpec carry, so a draw list reads the same in both.
*Author: Silvano Malfatti
************************************************************************/

import Foundation

public struct SGPaint: Equatable
{
	public var color: SGColor
	public var filled: Bool
	public var strokeWidth: Double

	public init(color: SGColor, filled: Bool = true, strokeWidth: Double = 1)
	{
		self.color = color
		self.filled = filled
		self.strokeWidth = strokeWidth
	}

	public static func fill(_ color: SGColor) -> SGPaint
	{
		return SGPaint(color: color, filled: true)
	}

	public static func stroke(_ color: SGColor, width: Double = 1) -> SGPaint
	{
		return SGPaint(color: color, filled: false, strokeWidth: width)
	}
}

public enum SGTextAlign: String
{
	case left, center, right
}

public struct SGTextStyle: Equatable, Hashable
{
	public var fontSize: Double
	public var color: SGColor
	public var fontFamily: String?
	public var bold: Bool
	public var italic: Bool
	public var align: SGTextAlign
	//Espaco a mais entre letras, em unidades de design
	public var letterSpacing: Double

	public init(fontSize: Double = 24, color: SGColor = .white, fontFamily: String? = nil,
	            bold: Bool = false, italic: Bool = false, align: SGTextAlign = .left, letterSpacing: Double = 0)
	{
		self.fontSize = fontSize
		self.color = color
		self.fontFamily = fontFamily
		self.bold = bold
		self.italic = italic
		self.align = align
		self.letterSpacing = letterSpacing
	}

	//Os mesmos presets do motor Dart (regras de UI a 3 metros: HUD >= 32)
	public static let hud = SGTextStyle(fontSize: 32, bold: true)
	public static let menu = SGTextStyle(fontSize: 48, bold: true, align: .center)
	public static let title = SGTextStyle(fontSize: 72, bold: true, align: .center)
	public static let caption = SGTextStyle(fontSize: 24)

	public func with(fontSize: Double? = nil, color: SGColor? = nil, bold: Bool? = nil,
	                 italic: Bool? = nil, align: SGTextAlign? = nil, fontFamily: String?? = nil,
	                 letterSpacing: Double? = nil) -> SGTextStyle
	{
		return SGTextStyle(fontSize: fontSize ?? self.fontSize,
		                   color: color ?? self.color,
		                   fontFamily: fontFamily ?? self.fontFamily,
		                   bold: bold ?? self.bold,
		                   italic: italic ?? self.italic,
		                   align: align ?? self.align,
		                   letterSpacing: letterSpacing ?? self.letterSpacing)
	}

	public func hash(into hasher: inout Hasher)
	{
		hasher.combine(fontSize); hasher.combine(color.argb); hasher.combine(fontFamily)
		hasher.combine(bold); hasher.combine(italic); hasher.combine(align); hasher.combine(letterSpacing)
	}
}

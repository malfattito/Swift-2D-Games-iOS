/***********************************************************************
*Name: SGColor
*Description: a colour as the engine and the draw lists see it: four
*             components in [0, 1] and an ARGB32 code (#AARRGGBB), the same
*             text form the Dart engine writes in its goldens.
*Author: Silvano Malfatti
************************************************************************/

import CoreGraphics
import Foundation

public struct SGColor: Equatable
{
	public var red: Double
	public var green: Double
	public var blue: Double
	public var alpha: Double

	public init(red: Double, green: Double, blue: Double, alpha: Double = 1)
	{
		self.red = red; self.green = green; self.blue = blue; self.alpha = alpha
	}

	//Codigo ARGB32, como Color(0xFFRRGGBB) no Dart
	public init(argb: UInt32)
	{
		alpha = Double((argb >> 24) & 0xFF) / 255.0
		red = Double((argb >> 16) & 0xFF) / 255.0
		green = Double((argb >> 8) & 0xFF) / 255.0
		blue = Double(argb & 0xFF) / 255.0
	}

	//Le os componentes de um CGColor (RGB ou cinza), para a API herdada
	public init(cgColor: CGColor)
	{
		let c = cgColor.components ?? []
		switch c.count
		{
		case 4: self.init(red: Double(c[0]), green: Double(c[1]), blue: Double(c[2]), alpha: Double(c[3]))
		case 3: self.init(red: Double(c[0]), green: Double(c[1]), blue: Double(c[2]), alpha: 1)
		case 2: self.init(red: Double(c[0]), green: Double(c[0]), blue: Double(c[0]), alpha: Double(c[1]))
		case 1: self.init(red: Double(c[0]), green: Double(c[0]), blue: Double(c[0]), alpha: 1)
		default: self.init(red: 0, green: 0, blue: 0, alpha: 1)
		}
	}

	public var argb: UInt32
	{
		func byte(_ v: Double) -> UInt32 { return UInt32((min(1, max(0, v)) * 255).rounded()) }
		return (byte(alpha) << 24) | (byte(red) << 16) | (byte(green) << 8) | byte(blue)
	}

	//No espaco DeviceRGB: o init(red:green:blue:alpha:) cria em GenericRGB e
	//a conversao ao desenhar muda os componentes (magenta vira 255,64,255)
	public var cgColor: CGColor
	{
		let components: [CGFloat] = [CGFloat(red), CGFloat(green), CGFloat(blue), CGFloat(alpha)]
		return CGColor(colorSpace: CGColorSpaceCreateDeviceRGB(), components: components)
			?? CGColor(red: CGFloat(red), green: CGFloat(green), blue: CGFloat(blue), alpha: CGFloat(alpha))
	}

	public func withAlpha(_ alpha: Double) -> SGColor
	{
		return SGColor(red: red, green: green, blue: blue, alpha: alpha)
	}

	public static let black = SGColor(red: 0, green: 0, blue: 0)
	public static let white = SGColor(red: 1, green: 1, blue: 1)
	public static let transparent = SGColor(red: 0, green: 0, blue: 0, alpha: 0)
	public static let yellow = SGColor(red: 1, green: 1, blue: 0)
	public static let magenta = SGColor(red: 1, green: 0, blue: 1)
}

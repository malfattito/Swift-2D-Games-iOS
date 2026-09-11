/***********************************************************************
*Name: SGFont
*Description: a text object of the scene (the JGFont of the Java engine):
*             position, text, colour, alignment and font. Drawn by the
*             renderer in the HUD pass, in design units.
*Author: Silvano Malfatti
*Date: 01/05/20
************************************************************************/

import CoreGraphics
import Foundation

public final class SGFont
{
	//How the text sits against its position
	public static let LEFT = 0
	public static let CENTER = 1
	public static let RIGHT = 2

	//Font styles, mirroring java.awt.Font
	public static let PLAIN = 0
	public static let BOLD = 1
	public static let ITALIC = 2

	//Class attributes
	public var position = SGVector2D(0, 0)
	public var text = ""
	public var color = SGColor.white
	public var alignment = SGFont.LEFT
	public var visible = true
	public var autoRender = true

	public weak var gameManager: SGEngine?
	private var family: String
	private var fontStyle: Int
	private var size: Int

	init(_ manager: SGEngine?, _ family: String, _ style: Int, _ size: Int)
	{
		gameManager = manager
		self.family = family
		fontStyle = style
		self.size = size
	}

	public func setFont(_ family: String, _ style: Int, _ size: Int)
	{
		self.family = family
		fontStyle = style
		self.size = size
	}

	public func setSize(_ size: Int)
	{
		self.size = size
	}

	//O estilo que o renderer recebe
	public var style: SGTextStyle
	{
		let align: SGTextAlign = alignment == SGFont.CENTER ? .center : (alignment == SGFont.RIGHT ? .right : .left)
		return SGTextStyle(fontSize: Double(size), color: color, fontFamily: family,
		                   bold: fontStyle & SGFont.BOLD != 0, italic: fontStyle & SGFont.ITALIC != 0, align: align)
	}

	public func getWidth() -> Double
	{
		return SGText.measure(text, style: style).width
	}

	public func getHeight() -> Double
	{
		let m = SGText.measure(text, style: style)
		return m.ascent + m.descent
	}

	public func getLeft() -> Int
	{
		let x = position.getX()
		if alignment == SGFont.CENTER { return Int((x - getWidth() / 2.0).rounded(.down)) }
		if alignment == SGFont.RIGHT { return Int((x - getWidth()).rounded(.down)) }
		return Int(x.rounded(.down))
	}

	public func getRight() -> Int
	{
		return getLeft() + Int(getWidth())
	}

	public func setPosition(_ x: Double, _ y: Double)
	{
		position.setXY(x, y)
	}

	//Centraliza na largura do design, na altura pedida
	public func centerOnScreen(_ y: Double)
	{
		alignment = SGFont.CENTER
		setPosition(gameManager?.viewport.center.x ?? 0, y)
	}

	public func render(_ renderer: SGRenderer)
	{
		if !visible || text.isEmpty
		{
			return
		}

		renderer.drawText(text, at: position, style: style)
	}
}

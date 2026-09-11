/***********************************************************************
*Name: SGFont
*Description: a line of text on the screen. Holds the typeface, the size, the
*             colour and where it sits, so a scene stops carrying that state in
*             loose variables and stops measuring by hand to centre a line.
*
*             The level renders its texts after the layers and the sprites, so
*             a text is always over the scene.
*Author: Silvano Malfatti
*Date: 22/07/26
************************************************************************/

import CoreGraphics
import CoreText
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
	public var color: CGColor = CGColor(red: 1, green: 1, blue: 1, alpha: 1)
	public var alignment = SGFont.LEFT
	public var visible = true
	public var autoRender = true

	public weak var gameManager: SGEngine?
	private var font: CTFont

	/***********************************************************
	*Name: SGFont
	*Description: constructor
	*Parameters: SGEngine, String, Int, Int
	*Return: none
	************************************************************/
	init(_ manager: SGEngine?, _ family: String, _ style: Int, _ size: Int)
	{
		gameManager = manager
		font = SGFont.makeFont(family, style, size)
	}

	private static func makeFont(_ family: String, _ style: Int, _ size: Int) -> CTFont
	{
		//Resolve o estilo por traits, para casar com o Font.BOLD/ITALIC do Java
		var traits: CTFontSymbolicTraits = []
		if style & BOLD != 0 { traits.insert(.traitBold) }
		if style & ITALIC != 0 { traits.insert(.traitItalic) }

		let base = CTFontCreateWithName(family as CFString, CGFloat(size), nil)

		if traits.isEmpty
		{
			return base
		}

		return CTFontCreateCopyWithSymbolicTraits(base, CGFloat(size), nil, traits, traits) ?? base
	}

	public func setFont(_ family: String, _ style: Int, _ size: Int)
	{
		font = SGFont.makeFont(family, style, size)
	}

	public func setSize(_ size: Int)
	{
		font = CTFontCreateCopyWithAttributes(font, CGFloat(size), nil, nil)
	}

	/***********************************************************
	*Name: getWidth
	*Description: how wide the text is on screen. Unlike the Java engine, Core
	*             Text can measure even before the window exists.
	*Parameters: none
	*Return: Double
	************************************************************/
	public func getWidth() -> Double
	{
		if text.isEmpty
		{
			return 0
		}

		let line = makeLine()
		return CTLineGetTypographicBounds(line, nil, nil, nil)
	}

	/***********************************************************
	*Name: getHeight
	*Description: from the top of the tallest letter to the bottom of the ones
	*             that hang below the line
	*Parameters: none
	*Return: Double
	************************************************************/
	public func getHeight() -> Double
	{
		return Double(CTFontGetAscent(font) + CTFontGetDescent(font))
	}

	/***********************************************************
	*Name: getLeft
	*Description: where the first letter starts, depending on the alignment.
	*             Rounded down, matching (width - textWidth) / 2.
	*Parameters: none
	*Return: Int
	************************************************************/
	public func getLeft() -> Int
	{
		let x = position.getX()

		if alignment == SGFont.CENTER
		{
			return Int((x - getWidth() / 2.0).rounded(.down))
		}

		if alignment == SGFont.RIGHT
		{
			return Int((x - getWidth()).rounded(.down))
		}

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

	/***********************************************************
	*Name: centerOnScreen
	*Description: puts the text in the middle of the drawing area, keeping the
	*             baseline it rests on
	*Parameters: Double
	*Return: none
	************************************************************/
	public func centerOnScreen(_ y: Double)
	{
		alignment = SGFont.CENTER

		if let window = gameManager?.windowManager
		{
			setPosition(Double(window.getResolutionWidth()) / 2.0, y)
		}
	}

	private func makeLine() -> CTLine
	{
		let attributes: [NSAttributedString.Key: Any] = [
			.init(kCTFontAttributeName as String): font,
			.init(kCTForegroundColorAttributeName as String): color
		]
		return CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
	}

	/***********************************************************
	*Name: render
	*Description: draws the text with y as the baseline. The back buffer is
	*             y-down, so the glyphs are flipped locally so they are not
	*             mirrored.
	*Parameters: none
	*Return: none
	************************************************************/
	public func render()
	{
		if !visible || text.isEmpty
		{
			return
		}

		guard let g = gameManager?.windowManager?.context else
		{
			return
		}

		let line = makeLine()

		g.saveGState()
		g.textMatrix = .identity
		g.translateBy(x: CGFloat(getLeft()), y: CGFloat(position.getY()))
		g.scaleBy(x: 1, y: -1)
		g.textPosition = .zero
		CTLineDraw(line, g)
		g.restoreGState()
	}
}

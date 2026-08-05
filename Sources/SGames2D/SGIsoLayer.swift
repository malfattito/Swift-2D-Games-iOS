/***********************************************************************
*Name: SGIsoLayer
*Description: tile layer in isometric projection. The blocks are diamonds drawn
*             inside rectangles of blockSize, arranged so that walking one
*             column goes down and to the right, and one line goes down and to
*             the left.
*Author: Silvano Malfatti
*Date: 01/05/20
************************************************************************/

import CoreGraphics
import Foundation

public final class SGIsoLayer: SGLayer
{
	/***********************************************************
	*Name: cellToScreen
	*Description: top left corner of the rectangle that holds the diamond
	************************************************************/
	public override func cellToScreen(_ column: Int, _ line: Int) -> SGVector2D
	{
		let halfWidth = blockSize.getX() / 2.0
		let halfHeight = blockSize.getY() / 2.0

		return SGVector2D(offset.getX() + Double(column - line) * halfWidth,
		                  offset.getY() + Double(column + line) * halfHeight)
	}

	/***********************************************************
	*Name: screenToCell
	*Description: block whose diamond contains a screen position. In map
	*             coordinates the diamond becomes a square, so rounding suffices.
	************************************************************/
	public override func screenToCell(_ screenX: Double, _ screenY: Double) -> SGVector2D
	{
		let halfWidth = blockSize.getX() / 2.0
		let halfHeight = blockSize.getY() / 2.0

		let u = ((screenX - offset.getX()) - halfWidth) / halfWidth
		let v = ((screenY - offset.getY()) - halfHeight) / halfHeight

		return SGVector2D(((u + v) / 2.0).rounded(), ((v - u) / 2.0).rounded())
	}

	/***********************************************************
	*Name: render
	*Description: draws the diamonds that fall inside the screen, repeating the
	*             map. Visited by growing column+line, which is growing screen y
	*             - painter order, so a block never covers one in front of it.
	*Parameters: none
	*Return: none
	************************************************************/
	public override func render()
	{
		guard isReadyToRender(),
		      let window = gameManager?.windowManager
		else
		{
			return
		}

		let g = window.context
		let halfWidth = blockSize.getX() / 2.0
		let halfHeight = blockSize.getY() / 2.0
		let blockWidth = blockSize.getX()
		let blockHeight = blockSize.getY()
		let offsetX = offset.getX()
		let offsetY = offset.getY()
		let columns = Int(layerSize.getX())
		let lines = Int(layerSize.getY())

		let screenWidth = Double(window.getResolutionWidth())
		let screenHeight = Double(window.getResolutionHeight())

		//A soma coluna+linha define o y da faixa. So interessam as que tocam a tela.
		let firstDepth = Int(((-blockHeight - offsetY) / halfHeight).rounded(.down))
		let lastDepth = Int(((screenHeight - offsetY) / halfHeight).rounded(.up))

		for depth in firstDepth ... max(firstDepth, lastDepth)
		{
			let firstColumn = (Double(depth) + (-blockWidth - offsetX) / halfWidth) / 2.0
			let lastColumn = (Double(depth) + (screenWidth - offsetX) / halfWidth) / 2.0
			let y = Int(offsetY + Double(depth) * halfHeight)

			let colStart = Int(firstColumn.rounded(.down))
			let colEnd = Int(lastColumn.rounded(.up))

			guard colStart <= colEnd else { continue }

			for column in colStart ... colEnd
			{
				let line = depth - column
				let blockIndex = SGLayer.wrap(column, columns) + SGLayer.wrap(line, lines) * columns

				guard let frame = vetBlocks[blockIndex] else { continue }

				let x = Int(offsetX + Double(column - line) * halfWidth)
				drawBlock(frame, x, y, g)
			}
		}
	}
}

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
	public override func render(_ renderer: SGRenderer)
	{
		guard isReadyToRender() else { return }
		beginRender(renderer)

		let cull = renderer.cullRect
		guard !cull.isNull, !cull.isEmpty else { return }

		let halfWidth = blockSize.getX() / 2.0
		let halfHeight = blockSize.getY() / 2.0
		let blockWidth = blockSize.getX()
		let blockHeight = blockSize.getY()
		let offsetX = drawOffset.x
		let offsetY = drawOffset.y
		let columns = Int(layerSize.getX())
		let lines = Int(layerSize.getY())

		//A soma coluna+linha define o y da faixa. So interessam as que tocam a
		//area visivel (o cull do renderer, no espaco da camada).
		let firstDepth = Int(((Double(cull.minY) - blockHeight - offsetY) / halfHeight).rounded(.down))
		let lastDepth = Int(((Double(cull.maxY) - offsetY) / halfHeight).rounded(.up))

		for depth in firstDepth ... max(firstDepth, lastDepth)
		{
			let firstColumn = (Double(depth) + (Double(cull.minX) - blockWidth - offsetX) / halfWidth) / 2.0
			let lastColumn = (Double(depth) + (Double(cull.maxX) - offsetX) / halfWidth) / 2.0
			let y = offsetY + Double(depth) * halfHeight

			let colStart = Int(firstColumn.rounded(.down))
			let colEnd = Int(lastColumn.rounded(.up))

			guard colStart <= colEnd else { continue }

			for column in colStart ... colEnd
			{
				let line = depth - column
				let blockIndex = SGLayer.wrap(column, columns) + SGLayer.wrap(line, lines) * columns

				guard blockIndex < vetBlocks.count, let frame = vetBlocks[blockIndex] else { continue }

				let x = offsetX + Double(column - line) * halfWidth
				drawBlock(renderer, frame, x, y)
			}
		}
	}
}

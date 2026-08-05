/***********************************************************************
*Name: SGOrthoLayer
*Description: tile layer in orthogonal projection: the blocks form a
*             rectangular grid aligned with the screen
*Author: Silvano Malfatti
*Date: 01/05/20
************************************************************************/

import CoreGraphics
import Foundation

public final class SGOrthoLayer: SGLayer
{
	/***********************************************************
	*Name: cellToScreen
	*Description: top left corner of a block on the screen
	************************************************************/
	public override func cellToScreen(_ column: Int, _ line: Int) -> SGVector2D
	{
		return SGVector2D(offset.getX() + Double(column) * blockSize.getX(),
		                  offset.getY() + Double(line) * blockSize.getY())
	}

	/***********************************************************
	*Name: screenToCell
	*Description: block under a screen position
	************************************************************/
	public override func screenToCell(_ screenX: Double, _ screenY: Double) -> SGVector2D
	{
		return SGVector2D((screenX - offset.getX()) / blockSize.getX(),
		                  (screenY - offset.getY()) / blockSize.getY()).floored()
	}

	/***********************************************************
	*Name: render
	*Description: draws the blocks that fall inside the screen, repeating the
	*             map in both directions. Faithful port of JGOrthoLayer.render.
	*Parameters: none
	*Return: none
	************************************************************/
	public override func render()
	{
		guard isReadyToRender(),
		      let engine = gameManager,
		      let window = engine.windowManager
		else
		{
			return
		}

		let g = window.context
		let blockW = blockSize.getX()
		let blockH = blockSize.getY()
		let layerSizeX = Int(layerSize.getX())
		let layerSizeY = Int(layerSize.getY())

		var xBlock = 0
		var yBlock = 0
		var offsetX = offset.getX()
		var offsetY = offset.getY()

		//Calcula o inicio da layer em x caso offset seja maior que zero
		if offsetX > 0
		{
			let mult = Int(ceil(abs(offsetX) / blockW))
			xBlock = (layerSizeX - (mult % layerSizeX)) == layerSizeX ? 0 : (layerSizeX - (mult % layerSizeX))
			offsetX -= Double(mult) * blockW
		}
		let xPosition = offsetX
		let xStart = xBlock

		if offsetY > 0
		{
			let mult = Int(ceil(abs(offsetY) / blockH))
			yBlock = (layerSizeY - (mult % layerSizeY)) == layerSizeY ? 0 : (layerSizeY - (mult % layerSizeY))
			offsetY -= Double(mult) * blockH
		}

		let screenWidth = Double(window.getResolutionWidth())
		let screenHeight = Double(window.getResolutionHeight())

		while offsetY < screenHeight
		{
			xBlock = xStart
			offsetX = xPosition

			while offsetX < screenWidth
			{
				let blockIndex = xBlock + (yBlock * layerSizeX)

				if let frame = vetBlocks[blockIndex]
				{
					drawBlock(frame, Int(offsetX), Int(offsetY), g)
				}

				xBlock = (xBlock + 1) % layerSizeX
				offsetX += blockW
			}

			yBlock = (yBlock + 1) % layerSizeY
			offsetY += blockH
		}
	}
}

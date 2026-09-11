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

		//Comeca pelo primeiro bloco que toca a borda esquerda/superior da tela,
		//seja o offset positivo ou negativo (com offset negativo grande o laco
		//antigo comecava muito fora da tela e desenhava colunas invisiveis)
		let startX = SGOrthoLayer.firstVisibleBlock(offset.getX(), blockW, layerSizeX)
		let startY = SGOrthoLayer.firstVisibleBlock(offset.getY(), blockH, layerSizeY)

		var xBlock = startX.block
		var yBlock = startY.block
		var offsetX = startX.screen
		var offsetY = startY.screen
		let xPosition = offsetX
		let xStart = xBlock

		let screenWidth = Double(window.getResolutionWidth())
		let screenHeight = Double(window.getResolutionHeight())

		while offsetY < screenHeight
		{
			xBlock = xStart
			offsetX = xPosition

			while offsetX < screenWidth
			{
				let blockIndex = xBlock + (yBlock * layerSizeX)

				if blockIndex < vetBlocks.count, let frame = vetBlocks[blockIndex]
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

	/***********************************************************
	*Name: firstVisibleBlock
	*Description: for one axis, which block of the repeating map is the first
	*             one to touch screen coordinate 0 and where it is drawn (in
	*             (-block, 0]). Works for any sign of offset.
	*Parameters: Double (offset), Double (block size), Int (blocks in the map)
	*Return: (block index, screen position)
	************************************************************/
	static func firstVisibleBlock(_ offset: Double, _ block: Double, _ count: Int) -> (block: Int, screen: Double)
	{
		guard block > 0, count > 0 else { return (0, offset) }

		let period = block * Double(count)

		//Reduz o offset a um periodo do mapa, em (-period, 0]
		var screen = offset.truncatingRemainder(dividingBy: period)
		if screen > 0
		{
			screen -= period
		}

		//Pula os blocos inteiros que ficaram a esquerda/acima da tela
		let skipped = Int((-screen / block).rounded(.down))
		screen += Double(skipped) * block

		return (skipped % count, screen)
	}
}

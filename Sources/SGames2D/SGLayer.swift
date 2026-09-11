/***********************************************************************
*Name: SGLayer
*Description: base of the tile layers. Holds the tileset, the block map and
*             the scrolling state; each subclass decides how the blocks are
*             placed on the screen.
*Author: Silvano Malfatti
*Date: 01/05/20
************************************************************************/

import CoreGraphics
import Foundation

open class SGLayer
{
	//Class attributes
	public var offset = SGVector2D()
	public var speed = SGVector2D()
	public weak var gameManager: SGEngine?

	//Mapa de blocos: o indice do quadro por celula, ou nil onde ha um buraco
	var vetBlocks: [Int?] = []
	var blockSize: SGVector2D
	var layerSize = SGVector2D()
	var vetColorIndex: [SGColorIndex] = []
	var visible = true
	var autoRender = false
	var tileColumns = 0

	//Tileset ja recortado em um CGImage por bloco, no formato que a tela usa
	private var vetTiles: [CGImage] = []

	/***********************************************************
	*Name: SGLayer
	*Description: constructor used when the map comes from a color image,
	*             which is the one that defines the layer size
	*Parameters: SGEngine, SGVector2D
	*Return: none
	************************************************************/
	public init(_ manager: SGEngine?, _ blockSize: SGVector2D)
	{
		self.blockSize = blockSize
		gameManager = manager
	}

	//Cada projecao decide como coloca os blocos na tela
	open func render() {}
	open func cellToScreen(_ column: Int, _ line: Int) -> SGVector2D { return SGVector2D() }
	open func screenToCell(_ screenX: Double, _ screenY: Double) -> SGVector2D { return SGVector2D() }

	public func setColorIndex(_ colorIndex: [SGColorIndex]) { vetColorIndex = colorIndex }
	public func getLayerSize() -> SGVector2D { return layerSize }
	public func getBlockSize() -> SGVector2D { return blockSize }
	public func getOffset() -> SGVector2D { return offset }
	public func getAutoRender() -> Bool { return autoRender }
	public func setAutoRender(_ value: Bool) { autoRender = value }
	public func setVisible(_ value: Bool) { visible = value }
	public func setSpeed(_ speed: SGVector2D) { self.speed = speed }

	/***********************************************************
	*Name: getFrameIndexByPosition / getFrameIndexByCell / getFrameIndexAt
	*Description: read the tile at a position/cell/screen point, wrapping the
	*             map in both directions exactly as the drawing does. Returns
	*             -1 where the map has a hole.
	************************************************************/
	public func getFrameIndexByPosition(_ position: Int) -> Int
	{
		if position < 0 || position >= vetBlocks.count
		{
			return -1
		}

		return vetBlocks[position] ?? -1
	}

	public func getFrameIndexByCell(_ column: Int, _ line: Int) -> Int
	{
		let columns = Int(layerSize.x)
		let lines = Int(layerSize.y)

		if columns <= 0 || lines <= 0
		{
			return -1
		}

		return getFrameIndexByPosition(SGLayer.wrap(column, columns) + SGLayer.wrap(line, lines) * columns)
	}

	public func getFrameIndexAt(_ screenX: Double, _ screenY: Double) -> Int
	{
		let cell = screenToCell(screenX, screenY)
		return getFrameIndexByCell(Int(cell.x), Int(cell.y))
	}

	public func isBlockAt(_ screenX: Double, _ screenY: Double) -> Bool
	{
		return getFrameIndexAt(screenX, screenY) >= 0
	}

	/***********************************************************
	*Name: wrap
	*Description: keeps an index inside the map, repeating it in both
	*             directions, always returning a non-negative rest
	************************************************************/
	static func wrap(_ value: Int, _ size: Int) -> Int
	{
		let rest = value % size
		return (rest < 0) ? rest + size : rest
	}

	/***********************************************************
	*Name: setTileImage
	*Description: set the tileset and slice it into one image per block
	*Parameters: URL
	*Return: none
	************************************************************/
	public func setTileImage(_ url: URL)
	{
		guard blockSize.x > 0, blockSize.y > 0 else
		{
			SGLog.error("SGLayer: o tamanho do bloco deve ser maior que zero (\(blockSize.x)x\(blockSize.y))")
			return
		}

		//Tileset ausente vira um xadrez magenta de 4x4 blocos (16 quadros), para
		//o mapa continuar desenhando algo visivel em vez de derrubar o jogo
		let tile = SGImageManager.loadImageOrPlaceholder(url, width: 4 * Int(blockSize.x), height: 4 * Int(blockSize.y))

		tileColumns = tile.imageWidth / Int(blockSize.x)
		sliceTiles(tile)
	}

	private func sliceTiles(_ tile: SGImage)
	{
		let blockWidth = Int(blockSize.x)
		let blockHeight = Int(blockSize.y)
		let tileRows = tile.imageHeight / blockHeight

		vetTiles = []
		for index in 0 ..< (tileColumns * tileRows)
		{
			let fx = (index % tileColumns) * blockWidth
			let fy = (index / tileColumns) * blockHeight
			let rect = CGRect(x: fx, y: fy, width: blockWidth, height: blockHeight)

			if let quad = tile.frame(rect)
			{
				//Pre-invertido para o back buffer y-down: desenha com um unico g.draw
				vetTiles.append(SGImage.flippedVertically(quad))
			}
		}
	}

	/***********************************************************
	*Name: createEmptyMap
	*Description: sets up an empty block map of a given size in cells, to be
	*             filled by the game with setFrameIndex. The alternative to
	*             building the map from an indexed color image.
	*Parameters: SGVector2D
	*Return: none
	************************************************************/
	public func createEmptyMap(_ size: SGVector2D)
	{
		layerSize = size
		vetBlocks = [Int?](repeating: nil, count: Int(size.getX()) * Int(size.getY()))
	}

	/***********************************************************
	*Name: setFrameIndex / setFrameIndexByCell
	*Description: sets the tile of a block, by array position or by cell
	*Parameters: Int, Int / Int, Int, Int
	*Return: none
	************************************************************/
	public func setFrameIndex(_ index: Int, _ frameIndex: Int)
	{
		guard index >= 0 && index < vetBlocks.count else { return }
		vetBlocks[index] = frameIndex
	}

	public func setFrameIndexByCell(_ column: Int, _ line: Int, _ frameIndex: Int)
	{
		let columns = Int(layerSize.getX())
		let lines = Int(layerSize.getY())
		guard columns > 0 && lines > 0 else { return }
		setFrameIndex(SGLayer.wrap(column, columns) + SGLayer.wrap(line, lines) * columns, frameIndex)
	}

	/***********************************************************
	*Name: scrollLayer
	*Description: scroll the layer with the current speed
	************************************************************/
	public func scrollLayer()
	{
		offset.setX(offset.getX() + speed.getX())
		offset.setY(offset.getY() + speed.getY())
	}

	/***********************************************************
	*Name: drawBlock
	*Description: draws one block of the tileset at a screen position. The
	*             back buffer is y-down, so the tile CGImage is flipped inside
	*             its box, the same trick SGSprite uses.
	*Parameters: Int, Int, Int, CGContext
	*Return: none
	************************************************************/
	func drawBlock(_ frameIndex: Int, _ x: Int, _ y: Int, _ g: CGContext)
	{
		if frameIndex < 0 || frameIndex >= vetTiles.count
		{
			return
		}

		//Tile ja pre-invertido: um unico draw, sem transformacao local por bloco
		g.draw(vetTiles[frameIndex],
		       in: CGRect(x: CGFloat(x), y: CGFloat(y), width: CGFloat(blockSize.x), height: CGFloat(blockSize.y)))
	}

	/***********************************************************
	*Name: drawBlock (stretched)
	*Description: draws one block stretched to a given size. A layer that
	*             scrolls by fractions of a pixel cannot place two neighbours by
	*             truncating each origin on its own: one lands at 96 and the next
	*             at 193, and the row between them is painted by neither. Drawing
	*             each block up to where the next one starts closes that seam.
	*Parameters: Int, Int, Int, Int, Int, CGContext
	*Return: none
	************************************************************/
	func drawBlock(_ frameIndex: Int, _ x: Int, _ y: Int, _ w: Int, _ h: Int, _ g: CGContext)
	{
		guard let img = tile(frameIndex) else { return }

		//Tile ja pre-invertido: um unico draw esticado ate o tamanho pedido
		g.draw(img, in: CGRect(x: CGFloat(x), y: CGFloat(y), width: CGFloat(w), height: CGFloat(h)))
	}

	/***********************************************************
	*Name: tile
	*Description: the pre-sliced tile at a frame index, or nil when out of range
	*Parameters: Int
	*Return: CGImage?
	************************************************************/
	func tile(_ index: Int) -> CGImage?
	{
		guard index >= 0 && index < vetTiles.count else { return nil }
		return vetTiles[index]
	}

	func isReadyToRender() -> Bool
	{
		if !visible || vetBlocks.isEmpty || vetTiles.isEmpty
		{
			return false
		}

		return blockSize.x > 0 && blockSize.y > 0 && layerSize.x > 0 && layerSize.y > 0
	}

	/***********************************************************
	*Name: createLayer
	*Description: build the block map from an indexed color bitmap: each pixel
	*             color, matched through the color index, becomes a tile frame.
	*Parameters: URL
	*Return: none
	************************************************************/
	public func createLayer(_ url: URL)
	{
		guard let indexImage = SGImageManager.loadImage(url),
		      let pixels = indexImage.readRGBA()
		else
		{
			//Mapa ausente: uma grade 8x8 toda com o quadro 0, para a camada
			//existir e o problema ficar visivel na tela e no log
			SGLog.error("SGLayer: nao foi possivel carregar o mapa de cores \(url.path); usando mapa 8x8 do quadro 0")
			createEmptyMap(SGVector2D(8, 8))
			vetBlocks = [Int?](repeating: 0, count: vetBlocks.count)
			return
		}

		if vetColorIndex.isEmpty
		{
			SGLog.error("SGLayer: chame setColorIndex() antes de createLayer(); o mapa \(url.lastPathComponent) ficara vazio")
		}

		let imageWidth = indexImage.imageWidth
		let imageHeight = indexImage.imageHeight

		layerSize.setX(Double(imageWidth))
		layerSize.setY(Double(imageHeight))

		//Indexa as cores por valor RGB, como o HashMap do Java
		var colorTable: [Int: Int] = [:]
		for entry in vetColorIndex
		{
			colorTable[entry.rgb] = entry.frameIndex
		}

		vetBlocks = [Int?](repeating: nil, count: imageWidth * imageHeight)

		for x in 0 ..< imageWidth
		{
			for y in 0 ..< imageHeight
			{
				let p = (y * imageWidth + x) * 4
				let rgb = (Int(pixels[p]) << 16) | (Int(pixels[p + 1]) << 8) | Int(pixels[p + 2])

				//O laco externo e a coluna e o interno a linha, indexando em
				//x + y*width, igual ao motor Java
				vetBlocks[x + y * imageWidth] = colorTable[rgb]
			}
		}
	}

	open func free()
	{
		vetTiles.removeAll()
		vetBlocks.removeAll()
		gameManager = nil
	}
}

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

	//Offset do passo anterior (para interpolar o scroll entre passos) e o
	//offset que o quadro corrente desenha
	private var previousOffset: SGVector2D?
	var drawOffset = SGVector2D()
	public weak var gameManager: SGEngine?

	//Mapa de blocos: o indice do quadro por celula, ou nil onde ha um buraco
	var vetBlocks: [Int?] = []
	var blockSize: SGVector2D
	var layerSize = SGVector2D()
	var vetColorIndex: [SGColorIndex] = []
	var visible = true
	var autoRender = false
	var tileColumns = 0

	//O tileset: o renderer recorta e cacheia cada bloco pelo retangulo
	public private(set) var tileImage: SGImage?
	public private(set) var tileRows = 0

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

	//Cada projecao decide como coloca os blocos na tela, dentro do cullRect
	//do renderer (o retangulo visivel no espaco da camada)
	open func render(_ renderer: SGRenderer) {}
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
		tileRows = tile.imageHeight / Int(blockSize.y)
		tileImage = tile
	}

	public var tileCount: Int { return tileColumns * tileRows }

	//Retangulo de um bloco no tileset, ou nil fora da faixa
	public func tileRect(_ index: Int) -> CGRect?
	{
		guard index >= 0, index < tileCount, tileColumns > 0 else { return nil }
		return CGRect(x: Double(index % tileColumns) * blockSize.x, y: Double(index / tileColumns) * blockSize.y,
		              width: blockSize.x, height: blockSize.y)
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
		previousOffset = offset
		offset.setX(offset.getX() + speed.getX())
		offset.setY(offset.getY() + speed.getY())
	}

	//Um offset posto pela cena (teleporte) nao interpola
	public func snapOffset()
	{
		previousOffset = nil
	}

	//Fixa o offset deste quadro: entre o passo anterior e o atual
	func beginRender(_ renderer: SGRenderer)
	{
		if let previous = previousOffset, renderer.interpolation < 1
		{
			drawOffset = previous.lerp(offset, renderer.interpolation)
		}
		else
		{
			drawOffset = offset
		}
	}

	/***********************************************************
	*Name: drawBlock
	*Description: draws one block of the tileset through the renderer, in
	*             layer space; the renderer crops, flips and culls it.
	*Parameters: SGRenderer, Int, Double, Double [, Double, Double]
	*Return: none
	************************************************************/
	func drawBlock(_ renderer: SGRenderer, _ frameIndex: Int, _ x: Double, _ y: Double)
	{
		drawBlock(renderer, frameIndex, x, y, blockSize.x, blockSize.y)
	}

	//Um bloco esticado ate o tamanho pedido
	func drawBlock(_ renderer: SGRenderer, _ frameIndex: Int, _ x: Double, _ y: Double, _ w: Double, _ h: Double)
	{
		guard let image = tileImage, let source = tileRect(frameIndex) else { return }
		renderer.drawImageRect(image, source: source, destination: CGRect(x: x, y: y, width: w, height: h), opacity: 1)
	}

	func isReadyToRender() -> Bool
	{
		if !visible || vetBlocks.isEmpty || tileImage == nil || tileCount == 0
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
		tileImage = nil
		vetBlocks.removeAll()
		gameManager = nil
	}
}

/***********************************************************************
*Name: SGTopDownLayer
*Description: tile layer seen from above with perspective, in the style of the
*             first GTA. The floor is a grid aligned with the screen, and each
*             cell may carry a stack of blocks. The camera looks straight down
*             at one point of the screen: over that point only the roofs show,
*             and the further a building is from it the more its walls open out.
*
*             A wall face is a trapezoid, which an affine transform cannot draw.
*             Each floor is drawn as a parallelogram and the whole side is
*             clipped to the true trapezoid - here, context.clip(to: path),
*             which is native in Core Graphics and cleaner than the Java2D path.
*Author: Silvano Malfatti
*Date: 01/05/20
************************************************************************/

import CoreGraphics
import Foundation

public final class SGTopDownLayer: SGLayer
{
	//Um predio visivel: celula e distancia (ao quadrado) a camera
	private struct Building
	{
		let column: Int
		let line: Int
		let key: Double
	}

	private var vetHeights: [Int] = []
	private var maxHeight = 0
	private var wallFrameIndex = -1
	private var wallByRoof: [Int: Int] = [:]
	private var perspective = 0.12
	private var cameraCenter: SGVector2D?
	//Um sprite que a camera segue. SGVector2D e struct, entao setCameraCenter
	//guarda uma COPIA congelada da posicao; para seguir um ator use isto.
	private weak var cameraTarget: SGSprite?

	//Atores no chao, desenhados intercalados com os predios pela profundidade
	private var actors: [SGSprite]?

	// ---- geometria do chao --------------------------------------------------

	public override func cellToScreen(_ column: Int, _ line: Int) -> SGVector2D
	{
		return SGVector2D(offset.getX() + Double(column) * blockSize.getX(),
		                  offset.getY() + Double(line) * blockSize.getY())
	}

	public override func screenToCell(_ screenX: Double, _ screenY: Double) -> SGVector2D
	{
		return SGVector2D(((screenX - offset.getX()) / blockSize.getX()).rounded(.down),
		                  ((screenY - offset.getY()) / blockSize.getY()).rounded(.down))
	}

	// ---- ajustes ------------------------------------------------------------

	public func setPerspective(_ perspective: Double) { self.perspective = perspective }
	public func getPerspective() -> Double { return perspective }
	public func setCameraCenter(_ center: SGVector2D?) { cameraCenter = center }
	public func setCameraTarget(_ target: SGSprite?) { cameraTarget = target }
	public func setActors(_ actors: [SGSprite]?) { self.actors = actors }

	/***********************************************************
	*Name: setWallFrameIndex
	*Description: general wall tile, or per-kind wall keyed by the roof tile so
	*             a city can mix wall colors without a second map
	************************************************************/
	public func setWallFrameIndex(_ wallFrameIndex: Int)
	{
		self.wallFrameIndex = wallFrameIndex
	}

	public func setWallFrameIndex(_ roofFrameIndex: Int, _ wallFrameIndex: Int)
	{
		wallByRoof[roofFrameIndex] = wallFrameIndex
	}

	private func getWallFrameIndex(_ roofFrameIndex: Int) -> Int
	{
		return wallByRoof[roofFrameIndex] ?? wallFrameIndex
	}

	// ---- mapa de alturas ----------------------------------------------------

	/***********************************************************
	*Name: createHeightMap
	*Description: reads the height of each cell from a color image, the same way
	*             the floor is read; here the color index is the number of blocks
	*             stacked on the cell.
	*Parameters: URL, [SGColorIndex]
	*Return: none
	************************************************************/
	public func createHeightMap(_ url: URL, _ heightColors: [SGColorIndex])
	{
		guard let heightImage = SGImageManager.loadImage(url),
		      let pixels = heightImage.readRGBA()
		else
		{
			//Sem mapa de alturas a cidade fica plana, mas continua desenhando
			SGLog.error("SGTopDownLayer: nao foi possivel carregar o mapa de alturas \(url.path); a camada fica sem predios")
			return
		}

		let imageWidth = heightImage.imageWidth
		let imageHeight = heightImage.imageHeight

		if imageWidth != Int(layerSize.getX()) || imageHeight != Int(layerSize.getY())
		{
			SGLog.error("SGTopDownLayer: o mapa de alturas e \(imageWidth)x\(imageHeight) e o do chao e " +
			            "\(Int(layerSize.getX()))x\(Int(layerSize.getY())). Os dois precisam ter o mesmo tamanho; alturas ignoradas.")
			return
		}

		var colorTable: [Int: Int] = [:]
		for entry in heightColors
		{
			colorTable[entry.rgb] = entry.frameIndex
		}

		vetHeights = [Int](repeating: 0, count: imageWidth * imageHeight)

		for column in 0 ..< imageWidth
		{
			for line in 0 ..< imageHeight
			{
				let p = (line * imageWidth + column) * 4
				let rgb = (Int(pixels[p]) << 16) | (Int(pixels[p + 1]) << 8) | Int(pixels[p + 2])
				vetHeights[column + line * imageWidth] = colorTable[rgb] ?? 0
			}
		}

		updateMaxHeight()
	}

	public func setHeightByCell(_ column: Int, _ line: Int, _ height: Int)
	{
		let columns = Int(layerSize.getX())
		let lines = Int(layerSize.getY())

		guard columns > 0 && lines > 0 else { return }

		if vetHeights.isEmpty
		{
			vetHeights = [Int](repeating: 0, count: columns * lines)
		}

		vetHeights[SGLayer.wrap(column, columns) + SGLayer.wrap(line, lines) * columns] = max(0, height)
		maxHeight = max(maxHeight, height)
	}

	public func getHeightByCell(_ column: Int, _ line: Int) -> Int
	{
		let columns = Int(layerSize.getX())
		let lines = Int(layerSize.getY())

		guard !vetHeights.isEmpty, columns > 0, lines > 0 else { return 0 }

		return vetHeights[SGLayer.wrap(column, columns) + SGLayer.wrap(line, lines) * columns]
	}

	public func getHeightAt(_ screenX: Double, _ screenY: Double) -> Int
	{
		let column = Int(((screenX - offset.getX()) / blockSize.getX()).rounded(.down))
		let line = Int(((screenY - offset.getY()) / blockSize.getY()).rounded(.down))
		return getHeightByCell(column, line)
	}

	public override func getFrameIndexAt(_ screenX: Double, _ screenY: Double) -> Int
	{
		let column = Int(((screenX - offset.getX()) / blockSize.getX()).rounded(.down))
		let line = Int(((screenY - offset.getY()) / blockSize.getY()).rounded(.down))
		return getFrameIndexByCell(column, line)
	}

	public func isWallAt(_ screenX: Double, _ screenY: Double) -> Bool
	{
		return getHeightAt(screenX, screenY) > 0
	}

	private func updateMaxHeight()
	{
		maxHeight = vetHeights.max() ?? 0
	}

	private func getCameraX() -> Double
	{
		return cameraTarget?.position.x ?? cameraCenter?.getX()
			?? Double(gameManager?.windowManager?.getResolutionWidth() ?? 0) / 2.0
	}

	private func getCameraY() -> Double
	{
		return cameraTarget?.position.y ?? cameraCenter?.getY()
			?? Double(gameManager?.windowManager?.getResolutionHeight() ?? 0) / 2.0
	}

	// ---- desenho ------------------------------------------------------------

	/***********************************************************
	*Name: render
	*Description: draws the floor and then the buildings, from the ones far from
	*             the camera to the ones near it, so a near one can cover a far one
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
		let blockWidth = blockSize.getX()
		let blockHeight = blockSize.getY()
		let columns = Int(layerSize.getX())
		let lines = Int(layerSize.getY())
		let screenWidth = window.getResolutionWidth()
		let screenHeight = window.getResolutionHeight()

		let firstColumn = Int(((0 - offset.getX()) / blockWidth).rounded(.down))
		let lastColumn = Int((Double(screenWidth) - offset.getX()).rounded(.up) / blockWidth)
		let firstLine = Int(((0 - offset.getY()) / blockHeight).rounded(.down))
		let lastLine = Int((Double(screenHeight) - offset.getY()).rounded(.up) / blockHeight)

		//O CHAO
		for line in firstLine ... max(firstLine, lastLine)
		{
			for column in firstColumn ... max(firstColumn, lastColumn)
			{
				let blockIndex = SGLayer.wrap(column, columns) + SGLayer.wrap(line, lines) * columns

				guard let frame = vetBlocks[blockIndex] else { continue }

				let blockX = Int(offset.getX() + Double(column) * blockWidth)
				let blockY = Int(offset.getY() + Double(line) * blockHeight)
				let nextX = Int(offset.getX() + Double(column + 1) * blockWidth)
				let nextY = Int(offset.getY() + Double(line + 1) * blockHeight)

				drawBlock(frame, blockX, blockY, nextX - blockX, nextY - blockY, g)
			}
		}

		if vetHeights.isEmpty
		{
			return
		}

		//OS PREDIOS - a margem cresce com a altura possivel, pois um predio alto
		//se projeta para fora e pode aparecer com a base fora da tela
		let margin = 1 + Int(ceil(Double(maxHeight) * perspective *
		             Double(max(screenWidth, screenHeight)) / min(blockWidth, blockHeight)))

		let cameraX = getCameraX()
		let cameraY = getCameraY()

		let buildings = collectBuildings(firstColumn - margin, lastColumn + margin,
		                                 firstLine - margin, lastLine + margin,
		                                 cameraX, cameraY, blockWidth, blockHeight)

		drawBuildingsAndActors(buildings, cameraX, cameraY, g)
	}

	/***********************************************************
	*Name: collectBuildings
	*Description: gathers the cells with buildings in the visited area, each with
	*             its exact squared distance to the camera, ordered farthest first
	************************************************************/
	private func collectBuildings(_ firstColumn: Int, _ lastColumn: Int, _ firstLine: Int, _ lastLine: Int,
	                              _ cameraX: Double, _ cameraY: Double,
	                              _ blockWidth: Double, _ blockHeight: Double) -> [Building]
	{
		var buildings: [Building] = []

		for line in firstLine ... max(firstLine, lastLine)
		{
			for column in firstColumn ... max(firstColumn, lastColumn)
			{
				if getHeightByCell(column, line) <= 0
				{
					continue
				}

				let centerX = offset.getX() + (Double(column) + 0.5) * blockWidth
				let centerY = offset.getY() + (Double(line) + 0.5) * blockHeight
				let deltaX = centerX - cameraX
				let deltaY = centerY - cameraY

				//Distancia ao quadrado, exata (sem arredondar para blocos): e o
				//que impede a ordem de saltar quando a camera anda
				buildings.append(Building(column: column, line: line, key: deltaX * deltaX + deltaY * deltaY))
			}
		}

		//Do mais distante da camera para o mais proximo
		buildings.sort { $0.key > $1.key }
		return buildings
	}

	/***********************************************************
	*Name: drawBuildingsAndActors
	*Description: draws buildings and actors in one order, farthest from the
	*             camera to nearest. Each actor enters at its own depth, so a
	*             nearer building covers it and a farther one stays behind.
	************************************************************/
	private func drawBuildingsAndActors(_ buildings: [Building], _ cameraX: Double, _ cameraY: Double, _ g: CGContext)
	{
		//Atores ordenados por distancia decrescente, para casar com os predios
		let orderedActors: [SGSprite] = (actors ?? []).sorted
		{
			let a = ($0.position.getX() - cameraX, $0.position.getY() - cameraY)
			let b = ($1.position.getX() - cameraX, $1.position.getY() - cameraY)
			return (a.0 * a.0 + a.1 * a.1) > (b.0 * b.0 + b.1 * b.1)
		}

		func actorKey(_ sprite: SGSprite) -> Double
		{
			let dx = sprite.position.getX() - cameraX
			let dy = sprite.position.getY() - cameraY
			return dx * dx + dy * dy
		}

		var building = 0
		var actor = 0

		while building < buildings.count || actor < orderedActors.count
		{
			let drawActor: Bool
			if actor >= orderedActors.count
			{
				drawActor = false
			}
			else if building >= buildings.count
			{
				drawActor = true
			}
			else
			{
				drawActor = actorKey(orderedActors[actor]) >= buildings[building].key
			}

			if drawActor
			{
				orderedActors[actor].render()
				actor += 1
			}
			else
			{
				let b = buildings[building]
				drawBuilding(b.column, b.line, getHeightByCell(b.column, b.line), cameraX, cameraY, g)
				building += 1
			}
		}
	}

	/***********************************************************
	*Name: drawBuilding
	*Description: draws the walls that face the camera and then the roof
	************************************************************/
	private func drawBuilding(_ column: Int, _ line: Int, _ height: Int,
	                          _ cameraX: Double, _ cameraY: Double, _ g: CGContext)
	{
		let roofIndex = getFrameIndexByCell(column, line)
		let wallIndex = getWallFrameIndex(roofIndex)
		let blockWidth = blockSize.getX()
		let blockHeight = blockSize.getY()
		let x = offset.getX() + Double(column) * blockWidth
		let y = offset.getY() + Double(line) * blockHeight

		//Uma face encostada num vizinho da mesma altura e interna: nao desenha
		let westHeight = getHeightByCell(column - 1, line)
		let eastHeight = getHeightByCell(column + 1, line)
		let northHeight = getHeightByCell(column, line - 1)
		let southHeight = getHeightByCell(column, line + 1)

		//De que lado a camera esta, para saber quais faces ela ve
		let showsWest = x + blockWidth / 2.0 > cameraX
		let showsNorth = y + blockHeight / 2.0 > cameraY

		if showsWest
		{
			drawSide(wallIndex, x, y, x, y + blockHeight, height, westHeight, cameraX, cameraY, g)
		}
		else
		{
			drawSide(wallIndex, x + blockWidth, y, x + blockWidth, y + blockHeight, height, eastHeight, cameraX, cameraY, g)
		}

		if showsNorth
		{
			drawSide(wallIndex, x, y, x + blockWidth, y, height, northHeight, cameraX, cameraY, g)
		}
		else
		{
			drawSide(wallIndex, x, y + blockHeight, x + blockWidth, y + blockHeight, height, southHeight, cameraX, cameraY, g)
		}

		//O telhado usa o tile do chao, ampliado pela altura inteira, para
		//encostar no telhado do vizinho sem vao no meio
		if roofIndex >= 0
		{
			let scale = 1.0 + perspective * Double(height)
			drawScaled(roofIndex,
			           cameraX + (x - cameraX) * scale,
			           cameraY + (y - cameraY) * scale,
			           blockWidth * scale, blockHeight * scale, g)
		}
	}

	/***********************************************************
	*Name: drawSide
	*Description: draws every floor of one side, the whole side clipped to the
	*             true trapezoid so no floor spills past the base
	************************************************************/
	private func drawSide(_ wallIndex: Int, _ firstX: Double, _ firstY: Double, _ lastX: Double, _ lastY: Double,
	                      _ height: Int, _ neighbour: Int, _ cameraX: Double, _ cameraY: Double, _ g: CGContext)
	{
		let top = 1.0 + perspective * Double(height)

		//O trapezio de verdade da face inteira
		let path = CGMutablePath()
		path.move(to: CGPoint(x: firstX, y: firstY))
		path.addLine(to: CGPoint(x: lastX, y: lastY))
		path.addLine(to: CGPoint(x: cameraX + (lastX - cameraX) * top, y: cameraY + (lastY - cameraY) * top))
		path.addLine(to: CGPoint(x: cameraX + (firstX - cameraX) * top, y: cameraY + (firstY - cameraY) * top))
		path.closeSubpath()

		g.saveGState()
		g.addPath(path)
		g.clip()

		for floor in 0 ..< height
		{
			//Face encostada num vizinho da mesma altura e interna: pula
			if neighbour > floor
			{
				continue
			}

			drawWall(wallIndex, firstX, firstY, lastX, lastY,
			         1.0 + perspective * Double(floor), 1.0 + perspective * Double(floor + 1),
			         cameraX, cameraY, g)
		}

		g.restoreGState()
	}

	/***********************************************************
	*Name: drawWall
	*Description: one face between two floors. The affine draws a parallelogram
	*             (the extra slack goes below the base); the trapezoid clip in
	*             drawSide trims whatever spills.
	************************************************************/
	private func drawWall(_ wallIndex: Int, _ firstX: Double, _ firstY: Double, _ lastX: Double, _ lastY: Double,
	                      _ lower: Double, _ upper: Double, _ cameraX: Double, _ cameraY: Double, _ g: CGContext)
	{
		let baseFirstX = cameraX + (firstX - cameraX) * lower
		let baseFirstY = cameraY + (firstY - cameraY) * lower

		let topFirstX = cameraX + (firstX - cameraX) * upper
		let topFirstY = cameraY + (firstY - cameraY) * upper
		let topLastX = cameraX + (lastX - cameraX) * upper
		let topLastY = cameraY + (lastY - cameraY) * upper

		drawFace(wallIndex, baseFirstX, baseFirstY,
		         topLastX - topFirstX, topLastY - topFirstY,
		         topFirstX - baseFirstX, topFirstY - baseFirstY, g)
	}

	/***********************************************************
	*Name: drawScaled
	*Description: draws a tile stretched into an axis-aligned rectangle
	************************************************************/
	private func drawScaled(_ frameIndex: Int, _ x: Double, _ y: Double, _ width: Double, _ height: Double, _ g: CGContext)
	{
		guard let tile = tile(frameIndex) else { return }

		//Tile ja pre-invertido: um unico draw no retangulo pedido
		g.draw(tile, in: CGRect(x: x, y: y, width: width, height: height))
	}

	/***********************************************************
	*Name: drawFace
	*Description: paints the wall tile over one parallelogram face. Texture (s,t)
	*             maps to origin + s*edge + t*rise, via a CGAffineTransform. The
	*             back buffer is y-down, so the tile is flipped locally, the same
	*             as every other image the engine draws.
	************************************************************/
	private func drawFace(_ wallIndex: Int, _ originX: Double, _ originY: Double,
	                      _ edgeX: Double, _ edgeY: Double, _ riseX: Double, _ riseY: Double, _ g: CGContext)
	{
		guard let tile = tile(wallIndex) else { return }

		let w = CGFloat(tile.width)
		let h = CGFloat(tile.height)

		let face = CGAffineTransform(a: CGFloat(edgeX) / w, b: CGFloat(edgeY) / w,
		                             c: CGFloat(riseX) / h, d: CGFloat(riseY) / h,
		                             tx: CGFloat(originX), ty: CGFloat(originY))

		//Tile ja pre-invertido: aplica so a face (paralelogramo) e desenha
		g.saveGState()
		g.concatenate(face)
		g.draw(tile, in: CGRect(x: 0, y: 0, width: w, height: h))
		g.restoreGState()
	}

	public override func free()
	{
		super.free()
		vetHeights = []
		wallByRoof.removeAll()
		cameraCenter = nil
		actors = nil
	}
}

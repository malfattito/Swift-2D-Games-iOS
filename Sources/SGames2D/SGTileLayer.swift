/***********************************************************************
*Name: SGTileLayer
*Description: a node that draws a tile map through a projection (ortho,
*             iso, top-down): scroll with wrapping per axis, zoom, opacity,
*             actors drawn depth-sorted among the cells, an optional
*             elevation map (blocks in iso, storeys in top-down), cell
*             queries for collision, and a half-texel seam inset on every
*             frame so scaled tiles show no neighbour. A port of the Dart
*             TileLayer, plus the API the Java-era scenes still use
*             (offset, setFrameIndexByCell, setHeightByCell, setActors...).
*Author: Silvano Malfatti
************************************************************************/

import CoreGraphics
import Foundation

public typealias SGLayer = SGTileLayer
public typealias SGOrthoLayer = SGTileLayer
public typealias SGIsoLayer = SGTileLayer
public typealias SGTopDownLayer = SGTileLayer

public final class SGTileLayer: SGNode
{
	public var map: SGTileMap
	public var tileset: SGSpriteSheet
	{
		didSet { if tileset !== oldValue { sourceRects.removeAll() } }
	}
	public var projection: SGTileProjection
	public var wrapX: Bool
	public var wrapY: Bool

	public var scroll = SGVector2D.zero
	//Em unidades por segundo
	public var scrollSpeed = SGVector2D.zero
	public var opacity = 1.0
	public var actors: [SGNode] = []
	//Pinta o que pertence ao chao, no espaco da camada: um alvo no asfalto,
	//uma marca de pneu, uma sombra. Chamado depois do chao e antes dos predios
	//e dos atores, entao os dois a cobrem. Vale nas projecoes que desenham o
	//chao de uma vez (ortogonal e top-down); a isometrica mistura chao e
	//altura faixa por faixa, e ali uma marca e um ator. O que empilhar no
	//renderer tem de desempilhar.
	public var groundPainter: ((SGTileLayer, SGRenderer) -> Void)?

	//Os atores sao atualizados pela camada (Dart); a API herdada os deixa
	//com a cena (vetSprites), entao desliga isto
	public var updatesActors = true

	//Elevacao por celula: blocos empilhados (iso) ou andares (top-down).
	//Tem de ter as dimensoes do mapa: uma leitura fora dele da a volta
	public var elevation: SGTileMap?
	{
		didSet
		{
			if let e = elevation, e.columns != map.columns || e.rows != map.rows
			{
				SGLog.warning("SGTileLayer: mapa de elevacao \(e.columns)x\(e.rows) difere do mapa \(map.columns)x\(map.rows)")
			}
		}
	}
	public var elevationFillFrame = -1
	public var blockHeightRatio = 0.5

	//Recuo do retangulo de origem de cada quadro, em texels. O motor Dart usa
	//0,5 porque o canvas dele filtra linear; aqui os renderers amostram
	//nearest (e o Metal recua meio texel por conta propria quando filtra
	//linear), entao o padrao e 0: o quadro inteiro, pixel a pixel. Os goldens
	//compartilhados com o Dart pedem 0,5 explicitamente.
	public var seamInset = 0.0
	{
		didSet { if seamInset != oldValue { sourceRects.removeAll() } }
	}

	public var zoom: Double
	{
		didSet { if zoom <= 0 { zoom = 1 } }
	}

	private var sourceRects: [Int: CGRect] = [:]
	private var reportedFrames: Set<Int> = []
	private var previousScroll: SGVector2D?
	private(set) var drawScroll = SGVector2D.zero

	//API herdada
	public weak var gameManager: SGEngine?
	public var autoRender = false

	//wrap por padrao so na projecao ortogonal (o rolamento infinito do
	//shooter); iso e top-down nascem finitos, como as fabricas herdadas
	public init(map: SGTileMap, tileset: SGSpriteSheet, projection: SGTileProjection = SGOrthoProjection(),
	            wrap: Bool? = nil, wrapX: Bool? = nil, wrapY: Bool? = nil, zoom: Double = 1, name: String? = nil)
	{
		self.map = map
		self.tileset = tileset
		self.projection = projection
		let wraps = wrap ?? (projection is SGOrthoProjection)
		self.wrapX = wrapX ?? wraps
		self.wrapY = wrapY ?? wraps
		self.zoom = zoom <= 0 ? 1 : zoom
		super.init(name: name)
		drawScroll = scroll
	}

	public var wrap: Bool
	{
		get { return wrapX && wrapY }
		set { wrapX = newValue; wrapY = newValue }
	}

	public func cellExists(_ cell: SGCell) -> Bool
	{
		return (wrapX || (cell.column >= 0 && cell.column < map.columns))
			&& (wrapY || (cell.row >= 0 && cell.row < map.rows))
	}

	public func cellExists(_ column: Int, _ row: Int) -> Bool
	{
		return cellExists(SGCell(column, row))
	}

	// ---- elevacao ----------------------------------------------------------------

	public var blockRise: Double { return tileScreenWidth * blockHeightRatio }

	public func elevationAt(_ cell: SGCell) -> Int
	{
		return elevation?.get(cell.column, cell.row) ?? 0
	}

	public var maxElevation: Int
	{
		guard let e = elevation else { return 0 }
		return max(0, e.maxValue)
	}

	public func isBlockedAt(_ point: SGVector2D) -> Bool
	{
		let cell = localToCell(point)
		return cellExists(cell) && elevationAt(cell) > 0
	}

	// ---- geometria ---------------------------------------------------------------

	public var tileScreenWidth: Double { return tileset.frameWidth * zoom }
	public var tileScreenHeight: Double { return tileset.frameHeight * zoom }
	public var mapScreenWidth: Double { return Double(map.columns) * tileScreenWidth }
	public var mapScreenHeight: Double { return Double(map.rows) * tileScreenHeight }

	public func zoomToVisibleRows(_ rows: Double, viewHeight: Double)
	{
		if rows > 0 && tileset.frameHeight > 0 { zoom = viewHeight / (rows * tileset.frameHeight) }
	}

	public func zoomToVisibleColumns(_ columns: Double, viewWidth: Double)
	{
		if columns > 0 && tileset.frameWidth > 0 { zoom = viewWidth / (columns * tileset.frameWidth) }
	}

	public func cellToLocal(_ column: Int, _ row: Int) -> SGVector2D
	{
		return projection.cellToLocal(self, column, row)
	}

	public func localToCell(_ point: SGVector2D) -> SGCell
	{
		return projection.localToCell(self, point)
	}

	public func pickCell(_ point: SGVector2D) -> SGCell?
	{
		return projection.pickCell(self, point)
	}

	public func cellOf(_ actor: SGNode) -> SGCell?
	{
		if let occupant = actor as? SGCellOccupant { return occupant.cell }
		return pickCell(actor.position)
	}

	public func frameAt(_ point: SGVector2D) -> Int
	{
		let cell = localToCell(point)
		guard cellExists(cell) else { return SGTileMap.empty }
		return map.get(cell.column, cell.row)
	}

	public func isFilledAt(_ point: SGVector2D) -> Bool
	{
		return frameAt(point) != SGTileMap.empty
	}

	//As celulas que uma caixa toca (projecao ortogonal)
	public func cellsOverlapping(_ box: SGAabb) -> [SGCell]
	{
		let tw = tileScreenWidth
		let th = tileScreenHeight
		guard tw > 0, th > 0 else { return [] }
		let firstColumn = Int(((box.left - scroll.x) / tw).rounded(.down))
		let lastColumn = Int(((box.right - scroll.x - 0.001) / tw).rounded(.down))
		let firstRow = Int(((box.top - scroll.y) / th).rounded(.down))
		let lastRow = Int(((box.bottom - scroll.y - 0.001) / th).rounded(.down))
		var cells: [SGCell] = []
		guard firstRow <= lastRow, firstColumn <= lastColumn else { return cells }
		for row in firstRow ... lastRow
		{
			for column in firstColumn ... lastColumn where cellExists(column, row)
			{
				cells.append(SGCell(column, row))
			}
		}
		return cells
	}

	public func overlapsBox(_ box: SGAabb, isSolid: ((Int) -> Bool)? = nil) -> Bool
	{
		for cell in cellsOverlapping(box)
		{
			let frame = map.get(cell.column, cell.row)
			if frame == SGTileMap.empty { continue }
			if isSolid == nil || isSolid!(frame) { return true }
		}
		return false
	}

	// ---- desenho -----------------------------------------------------------------

	//Retangulo do quadro no tileset com o inset de meio texel, em cache
	public func sourceRect(_ frame: Int) -> CGRect
	{
		let count = tileset.frameCount
		let index = frame < 0 ? 0 : (frame >= count ? count - 1 : frame)
		if index != frame && reportedFrames.insert(frame).inserted
		{
			//Um indice fora da folha (paleta errada) vira o quadro da ponta;
			//avisa uma vez por indice em vez de desenhar errado em silencio
			SGLog.warning("SGTileLayer: quadro \(frame) fora da folha de \(count) quadros; usando \(index)")
		}
		if let cached = sourceRects[index] { return cached }
		var rect = tileset.frameRect(index)
		if seamInset > 0 { rect = rect.insetBy(dx: seamInset, dy: seamInset) }
		sourceRects[index] = rect
		return rect
	}

	public func drawTile(_ renderer: SGRenderer, _ frame: Int, _ destination: CGRect)
	{
		renderer.drawImageRect(tileset.texture, source: sourceRect(frame), destination: destination, opacity: opacity)
	}

	public override func onUpdate(_ dt: TimeInterval)
	{
		previousScroll = scroll
		if scrollSpeed != .zero
		{
			scroll = projection.normalizeScroll(self, scroll + scrollSpeed * dt)
		}
		if updatesActors
		{
			for actor in actors { actor.update(dt) }
		}
	}

	//Um scroll posto pela cena (teleporte) nao interpola
	public func snapScroll()
	{
		previousScroll = nil
	}

	public override func onRender(_ renderer: SGRenderer)
	{
		if let previous = previousScroll, renderer.interpolation < 1
		{
			//Pelo caminho mais curto: um scroll que deu a volta no mapa entre
			//os dois passos nao faz o quadro intermediario saltar meio mapa
			let delta = projection.wrapScrollDelta(self, scroll - previous)
			drawScroll = previous + delta * renderer.interpolation
		}
		else
		{
			drawScroll = scroll
		}
		projection.render(self, renderer, renderer.cullRect)
	}

	// ---- API herdada do JGames2D ----------------------------------------------------

	public var offset: SGVector2D
	{
		get { return scroll }
		set { scroll = newValue }
	}

	//Velocidade por PASSO (como no Java), convertida para por segundo
	public func setSpeed(_ perStep: SGVector2D)
	{
		scrollSpeed = perStep / SGTimeManager.fixedDeltaTime
	}

	public func snapOffset() { snapScroll() }
	public func getAutoRender() -> Bool { return autoRender }
	public func setAutoRender(_ value: Bool) { autoRender = value }
	public func setVisible(_ value: Bool) { visible = value }
	public func getLayerSize() -> SGVector2D { return SGVector2D(Double(map.columns), Double(map.rows)) }
	public func getBlockSize() -> SGVector2D { return SGVector2D(tileset.frameWidth, tileset.frameHeight) }

	public func setFrameIndexByCell(_ column: Int, _ row: Int, _ frame: Int)
	{
		map.set(column, row, frame)
	}

	public func getFrameIndexByCell(_ column: Int, _ row: Int) -> Int
	{
		return cellExists(column, row) ? map.get(column, row) : SGTileMap.empty
	}

	public func getFrameIndexAt(_ x: Double, _ y: Double) -> Int
	{
		return frameAt(SGVector2D(x, y))
	}

	public func isBlockAt(_ x: Double, _ y: Double) -> Bool
	{
		return isFilledAt(SGVector2D(x, y))
	}

	public func setHeightByCell(_ column: Int, _ row: Int, _ height: Int)
	{
		if elevation == nil
		{
			elevation = SGTileMap(columns: map.columns, rows: map.rows, fill: 0)
		}
		elevation?.set(column, row, max(0, height))
	}

	public func getHeightByCell(_ column: Int, _ row: Int) -> Int
	{
		return cellExists(column, row) ? elevationAt(SGCell(column, row)) : 0
	}

	public func getHeightAt(_ x: Double, _ y: Double) -> Int
	{
		let cell = localToCell(SGVector2D(x, y))
		return getHeightByCell(cell.column, cell.row)
	}

	public func isWallAt(_ x: Double, _ y: Double) -> Bool
	{
		return getHeightAt(x, y) > 0
	}

	//Os atores da API herdada vivem em vetSprites: a cena os atualiza
	public func setActors(_ sprites: [SGSprite]?)
	{
		actors = sprites ?? []
		updatesActors = false
	}

	private var topDown: SGTopDownProjection? { return projection as? SGTopDownProjection }

	public func setWallFrameIndex(_ wall: Int) { topDown?.wallFrame = wall }
	public func setWallFrameIndex(_ roof: Int, _ wall: Int) { topDown?.setWallForRoof(roof, wall) }
	public func setPerspective(_ perspective: Double) { topDown?.perspective = perspective }
	public func getPerspective() -> Double { return topDown?.perspective ?? 0 }
	public func setCameraCenter(_ center: SGVector2D?) { topDown?.cameraCenter = center }
	public func setCameraTarget(_ target: SGSprite?) { topDown?.cameraTarget = target }

	public func free()
	{
		actors.removeAll()
		groundPainter = nil
		gameManager = nil
	}
}

/***********************************************************************
*Name: SGTileProjection
*Description: how a tile layer lays its cells out: orthogonal grid,
*             isometric diamonds (with per-cell elevation drawn as stacked
*             blocks) or the top-down city (SGTopDownProjection). Each
*             projection owns everything cell-related: cell <-> local
*             point, picking (elevation aware), scroll wrapping, drawing
*             only the cells inside the visible rectangle, and where the
*             layer's actors go in the depth order. Same maths as the Dart
*             TileProjection, so the two engines share tile goldens.
*Author: Silvano Malfatti
************************************************************************/

import CoreGraphics
import Foundation

open class SGTileProjection
{
	public init() {}

	open func cellToLocal(_ layer: SGTileLayer, _ column: Int, _ row: Int) -> SGVector2D
	{
		return .zero
	}

	open func localToCell(_ layer: SGTileLayer, _ point: SGVector2D) -> SGCell
	{
		return SGCell(0, 0)
	}

	//A celula sob o ponto, olhando de cima: com elevacao, o topo mais alto
	//que cobre o ponto vence. So os TOPOS sao testados (como no Dart): um
	//ponto na face lateral de um bloco alto cai na celula atras dele
	open func pickCell(_ layer: SGTileLayer, _ point: SGVector2D) -> SGCell?
	{
		let top = layer.maxElevation
		if top == 0
		{
			let cell = localToCell(layer, point)
			return layer.cellExists(cell) ? cell : nil
		}

		let rise = layer.blockRise
		var level = top
		while level >= 0
		{
			let cell = localToCell(layer, point + SGVector2D(0, Double(level) * rise))
			if layer.cellExists(cell) && layer.elevationAt(cell) == level
			{
				return cell
			}
			level -= 1
		}
		return nil
	}

	open func render(_ layer: SGTileLayer, _ renderer: SGRenderer, _ visible: CGRect) {}

	open func actorDepth(_ layer: SGTileLayer, _ actor: SGNode) -> Double
	{
		return actor.position.y
	}

	//Atores do mais fundo para o mais proximo; empates na ordem da lista
	open func renderActors(_ layer: SGTileLayer, _ renderer: SGRenderer)
	{
		let actors = layer.actors
		if actors.isEmpty { return }
		if actors.count == 1
		{
			actors[0].render(renderer)
			return
		}

		let depths = actors.map { actorDepth(layer, $0) }
		let order = actors.indices.sorted
		{
			depths[$0] != depths[$1] ? depths[$0] < depths[$1] : $0 < $1
		}
		for index in order
		{
			actors[index].render(renderer)
		}
	}

	open func normalizeScroll(_ layer: SGTileLayer, _ scroll: SGVector2D) -> SGVector2D
	{
		return scroll
	}

	//A diferenca entre dois scrolls pelo caminho mais curto: quando o scroll
	//da a volta no mapa, o quadro interpolado entre os dois passos nao pode
	//atravessar meio mapa (o render e periodico, entao o menor delta vale)
	open func wrapScrollDelta(_ layer: SGTileLayer, _ delta: SGVector2D) -> SGVector2D
	{
		return delta
	}

	//O menor representante de value no periodo: em [-periodo/2, periodo/2)
	static func shortest(_ value: Double, _ period: Double) -> Double
	{
		guard period > 0 else { return value }
		let r = SGOrthoProjection.euclidean(value, period)
		return r >= period / 2 ? r - period : r
	}
}

public final class SGOrthoProjection: SGTileProjection
{
	public override init() {}

	public override func cellToLocal(_ layer: SGTileLayer, _ column: Int, _ row: Int) -> SGVector2D
	{
		return SGVector2D(layer.scroll.x + Double(column) * layer.tileScreenWidth,
		                  layer.scroll.y + Double(row) * layer.tileScreenHeight)
	}

	public override func localToCell(_ layer: SGTileLayer, _ point: SGVector2D) -> SGCell
	{
		return SGCell(Int(((point.x - layer.scroll.x) / layer.tileScreenWidth).rounded(.down)),
		              Int(((point.y - layer.scroll.y) / layer.tileScreenHeight).rounded(.down)))
	}

	//Dobra o scroll num periodo do mapa, sempre em [0, periodo)
	public override func normalizeScroll(_ layer: SGTileLayer, _ scroll: SGVector2D) -> SGVector2D
	{
		var x = scroll.x
		var y = scroll.y
		if layer.wrapX && layer.mapScreenWidth > 0
		{
			x = SGOrthoProjection.euclidean(x, layer.mapScreenWidth)
		}
		if layer.wrapY && layer.mapScreenHeight > 0
		{
			y = SGOrthoProjection.euclidean(y, layer.mapScreenHeight)
		}
		return SGVector2D(x, y)
	}

	static func euclidean(_ value: Double, _ period: Double) -> Double
	{
		let r = value.truncatingRemainder(dividingBy: period)
		return r < 0 ? r + period : r
	}

	public override func wrapScrollDelta(_ layer: SGTileLayer, _ delta: SGVector2D) -> SGVector2D
	{
		var x = delta.x
		var y = delta.y
		if layer.wrapX && layer.mapScreenWidth > 0
		{
			x = SGTileProjection.shortest(x, layer.mapScreenWidth)
		}
		if layer.wrapY && layer.mapScreenHeight > 0
		{
			y = SGTileProjection.shortest(y, layer.mapScreenHeight)
		}
		return SGVector2D(x, y)
	}

	public override func render(_ layer: SGTileLayer, _ renderer: SGRenderer, _ visible: CGRect)
	{
		renderTiles(layer, renderer, visible)
		layer.groundPainter?(layer, renderer)
		renderActors(layer, renderer)
	}

	//O intervalo de celulas [primeira, ultima] que toca [minimo, maximo) num
	//eixo; sem wrap (ou com o cull ilimitado, quando uma transformacao
	//singular deixou o retangulo visivel infinito) fica dentro do mapa: nunca
	//se varre mais de um periodo
	static func cellRange(_ minimum: Double, _ maximum: Double, offset: Double, size: Double,
	                      count: Int, wraps: Bool) -> ClosedRange<Int>?
	{
		var first = 0
		var last = count - 1
		if !(minimum <= -1e8 && maximum >= 1e8)
		{
			first = Int(((minimum - offset) / size).rounded(.down))
			last = Int(((maximum - offset) / size).rounded(.up)) - 1
			if !wraps
			{
				first = max(0, first)
				last = min(count - 1, last)
			}
		}
		return first <= last ? first ... last : nil
	}

	//So as celulas dentro do retangulo visivel; cada bloco vai ate onde o
	//proximo comeca, para nao deixar costura com escala fracionaria
	public func renderTiles(_ layer: SGTileLayer, _ renderer: SGRenderer, _ visible: CGRect)
	{
		let tw = layer.tileScreenWidth
		let th = layer.tileScreenHeight
		guard tw > 0, th > 0 else { return }

		let map = layer.map
		let columns = map.columns
		let rows = map.rows
		let scroll = layer.drawScroll
		let sx = scroll.x
		let sy = scroll.y

		guard let columnRange = SGOrthoProjection.cellRange(Double(visible.minX), Double(visible.maxX), offset: sx, size: tw,
		                                                    count: columns, wraps: layer.wrapX),
		      let rowRange = SGOrthoProjection.cellRange(Double(visible.minY), Double(visible.maxY), offset: sy, size: th,
		                                                 count: rows, wraps: layer.wrapY)
		else
		{
			return
		}
		let firstColumn = columnRange.lowerBound
		let lastColumn = columnRange.upperBound
		let firstRow = rowRange.lowerBound
		let lastRow = rowRange.upperBound

		let wrappedFirstColumn = SGTileMap.wrapIndex(firstColumn, columns)
		for row in firstRow ... lastRow
		{
			let base = SGTileMap.wrapIndex(row, rows) * columns
			let y = sy + Double(row) * th
			let nextY = sy + Double(row + 1) * th
			var wrappedColumn = wrappedFirstColumn

			for column in firstColumn ... lastColumn
			{
				let frame = map.at(base + wrappedColumn)
				let nextColumn = wrappedColumn + 1
				wrappedColumn = nextColumn == columns ? 0 : nextColumn
				if frame < 0 { continue }

				let x = sx + Double(column) * tw
				let nextX = sx + Double(column + 1) * tw
				layer.drawTile(renderer, frame, CGRect(x: x, y: y, width: nextX - x, height: nextY - y))
			}
		}
	}
}

public final class SGIsoProjection: SGTileProjection
{
	public let diamondHeightRatio: Double

	public init(diamondHeightRatio: Double = 0.5)
	{
		self.diamondHeightRatio = diamondHeightRatio
	}

	public func diamondHeight(_ layer: SGTileLayer) -> Double
	{
		return layer.tileScreenWidth * diamondHeightRatio
	}

	public override func cellToLocal(_ layer: SGTileLayer, _ column: Int, _ row: Int) -> SGVector2D
	{
		let halfW = layer.tileScreenWidth / 2
		let halfH = diamondHeight(layer) / 2
		return SGVector2D(layer.scroll.x + Double(column - row) * halfW,
		                  layer.scroll.y + Double(column + row) * halfH)
	}

	public override func localToCell(_ layer: SGTileLayer, _ point: SGVector2D) -> SGCell
	{
		let halfW = layer.tileScreenWidth / 2
		let halfH = diamondHeight(layer) / 2
		let u = ((point.x - layer.scroll.x) - halfW) / halfW
		let v = ((point.y - layer.scroll.y) - halfH) / halfH
		return SGCell(Int(((u + v) / 2).rounded()), Int(((v - u) / 2).rounded()))
	}

	public override func actorDepth(_ layer: SGTileLayer, _ actor: SGNode) -> Double
	{
		let cell = layer.cellOf(actor) ?? localToCell(layer, actor.position)
		return Double(cell.column + cell.row)
	}

	//Com wrap o mapa se repete numa rede: uma volta em colunas desloca
	//(colunas*halfW, colunas*halfH) e uma volta em linhas
	//(-linhas*halfW, linhas*halfH). O scroll em coordenadas da rede (voltas
	//em colunas, voltas em linhas)
	private func latticeCoordinates(_ layer: SGTileLayer, _ scroll: SGVector2D) -> (Double, Double)?
	{
		let halfW = layer.tileScreenWidth / 2
		let halfH = diamondHeight(layer) / 2
		guard halfW > 0, halfH > 0, layer.map.columns > 0, layer.map.rows > 0 else { return nil }
		let u = scroll.x / halfW
		let v = scroll.y / halfH
		return ((u + v) / 2 / Double(layer.map.columns), (v - u) / 2 / Double(layer.map.rows))
	}

	private func fromLattice(_ layer: SGTileLayer, _ a: Double, _ b: Double) -> SGVector2D
	{
		let halfW = layer.tileScreenWidth / 2
		let halfH = diamondHeight(layer) / 2
		let columns = Double(layer.map.columns)
		let rows = Double(layer.map.rows)
		return SGVector2D((a * columns - b * rows) * halfW, (a * columns + b * rows) * halfH)
	}

	//Dobra o scroll numa volta da rede por eixo com wrap, para nao crescer
	//sem limite num rolamento continuo
	public override func normalizeScroll(_ layer: SGTileLayer, _ scroll: SGVector2D) -> SGVector2D
	{
		guard layer.wrapX || layer.wrapY, var (a, b) = latticeCoordinates(layer, scroll) else { return scroll }
		if layer.wrapX { a = SGOrthoProjection.euclidean(a, 1) }
		if layer.wrapY { b = SGOrthoProjection.euclidean(b, 1) }
		return fromLattice(layer, a, b)
	}

	public override func wrapScrollDelta(_ layer: SGTileLayer, _ delta: SGVector2D) -> SGVector2D
	{
		guard layer.wrapX || layer.wrapY, var (a, b) = latticeCoordinates(layer, delta) else { return delta }
		if layer.wrapX { a = SGTileProjection.shortest(a, 1) }
		if layer.wrapY { b = SGTileProjection.shortest(b, 1) }
		return fromLattice(layer, a, b)
	}

	// swiftlint:disable:next cyclomatic_complexity
	public override func render(_ layer: SGTileLayer, _ renderer: SGRenderer, _ visible: CGRect)
	{
		let tw = layer.tileScreenWidth
		let th = layer.tileScreenHeight
		guard tw > 0, th > 0 else { return }

		let halfW = tw / 2
		let halfH = diamondHeight(layer) / 2
		let scroll = layer.drawScroll
		let ox = scroll.x
		let oy = scroll.y
		let map = layer.map
		let rise = layer.blockRise
		let fill = layer.elevationFillFrame
		let lift = Double(layer.maxElevation) * rise

		//Cull ilimitado (transformacao singular acima da camada): um periodo
		//do mapa e nada mais, para o laco nao varrer o infinito
		let unbounded = visible.isUnbounded || Double(visible.width) > 1e8 || Double(visible.height) > 1e8

		//coluna + linha escolhe uma faixa horizontal; so as que tocam o
		//retangulo visivel importam (blocos pendem abaixo, elevacao sobe)
		let firstDepth = unbounded ? 0 : Int(((Double(visible.minY) - th - oy) / halfH).rounded(.down)) + 1
		let lastDepth = unbounded ? map.columns + map.rows - 2 : Int(((Double(visible.maxY) + lift - oy) / halfH).rounded(.up)) - 1

		var pendingActors: [Int: [SGNode]]?
		if !layer.actors.isEmpty
		{
			var bands: [Int: [SGNode]] = [:]
			for actor in layer.actors
			{
				bands[Int(actorDepth(layer, actor)), default: []].append(actor)
			}
			pendingActors = bands
		}

		if firstDepth <= lastDepth
		{
			for depth in firstDepth ... lastDepth
			{
				let y = oy + Double(depth) * halfH
				let firstColumn = unbounded
					? max(0, depth - (map.rows - 1))
					: Int(((Double(depth) + (Double(visible.minX) - tw - ox) / halfW) / 2).rounded(.down)) + 1
				let lastColumn = unbounded
					? min(map.columns - 1, depth)
					: Int(((Double(depth) + (Double(visible.maxX) - ox) / halfW) / 2).rounded(.up)) - 1

				if firstColumn <= lastColumn
				{
					for column in firstColumn ... lastColumn
					{
						let row = depth - column
						let cell = SGCell(column, row)
						if !layer.cellExists(cell) { continue }
						let frame = map.get(column, row)
						if frame < 0 { continue }

						let x = ox + Double(column - row) * halfW
						let levels = layer.elevationAt(cell)
						if levels > 0 && fill >= 0
						{
							for level in 0 ..< levels
							{
								layer.drawTile(renderer, fill, CGRect(x: x, y: y - Double(level) * rise, width: tw, height: th))
							}
						}
						layer.drawTile(renderer, frame, CGRect(x: x, y: y - Double(levels) * rise, width: tw, height: th))
					}
				}

				if let band = pendingActors?.removeValue(forKey: depth)
				{
					for actor in band { actor.render(renderer) }
				}
			}
		}

		//Atores em faixas fora da area desenhada tambem saem; o culling deles decide
		if let rest = pendingActors
		{
			for band in rest.keys.sorted()
			{
				for actor in rest[band] ?? [] { actor.render(renderer) }
			}
		}
	}
}

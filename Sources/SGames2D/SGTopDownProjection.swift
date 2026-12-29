/***********************************************************************
*Name: SGTopDownProjection
*Description: the GTA-1 city: an orthogonal floor, and every cell with an
*             elevation (storeys, from the layer's elevation map) becomes a
*             building whose roof is the floor tile pushed away from the
*             camera point by a perspective factor per storey, with walls
*             drawn storey by storey as parallelograms and clipped to the
*             building's silhouette. Buildings are drawn farthest first and
*             the layer's actors are interleaved by the same distance. A
*             port of the Dart TopDownProjection; the goldens are shared.
*Author: Silvano Malfatti
************************************************************************/

import CoreGraphics
import Foundation

public final class SGTopDownProjection: SGTileProjection
{
	private let floor = SGOrthoProjection()

	public var perspective: Double
	public var wallFrame: Int
	//Ponto de fuga fixo; sem ele, o centro da area visivel
	public var cameraCenter: SGVector2D?
	//Ou um no que a camera segue
	public weak var cameraTarget: SGNode?
	private var wallByRoof: [Int: Int] = [:]
	private var camera = SGVector2D.zero

	private struct Building
	{
		var column: Int
		var row: Int
		var height: Int
		var depth: Double
	}

	private var buildings: [Building] = []
	private var actorDepths: [Double] = []
	private var actorOrder: [Int] = []

	public init(perspective: Double = 0.12, wallFrame: Int = -1, cameraCenter: SGVector2D? = nil,
	            wallForRoof: [Int: Int] = [:])
	{
		self.perspective = perspective
		self.wallFrame = wallFrame
		self.cameraCenter = cameraCenter
		wallByRoof = wallForRoof
	}

	public func setWallForRoof(_ roof: Int, _ wall: Int)
	{
		wallByRoof[roof] = wall
	}

	public func wallFrameForRoof(_ roof: Int) -> Int
	{
		return wallByRoof[roof] ?? wallFrame
	}

	public override func cellToLocal(_ layer: SGTileLayer, _ column: Int, _ row: Int) -> SGVector2D
	{
		return floor.cellToLocal(layer, column, row)
	}

	public override func localToCell(_ layer: SGTileLayer, _ point: SGVector2D) -> SGCell
	{
		return floor.localToCell(layer, point)
	}

	public override func normalizeScroll(_ layer: SGTileLayer, _ scroll: SGVector2D) -> SGVector2D
	{
		return floor.normalizeScroll(layer, scroll)
	}

	public override func wrapScrollDelta(_ layer: SGTileLayer, _ delta: SGVector2D) -> SGVector2D
	{
		return floor.wrapScrollDelta(layer, delta)
	}

	public override func pickCell(_ layer: SGTileLayer, _ point: SGVector2D) -> SGCell?
	{
		let cell = localToCell(layer, point)
		return layer.cellExists(cell) ? cell : nil
	}

	public override func actorDepth(_ layer: SGTileLayer, _ actor: SGNode) -> Double
	{
		let p = actor.position
		return SGTopDownProjection.depth(p.x - camera.x, p.y - camera.y)
	}

	private static func depth(_ dx: Double, _ dy: Double) -> Double
	{
		return -(dx * dx + dy * dy)
	}

	private static func neighbourHeight(_ layer: SGTileLayer, _ column: Int, _ row: Int) -> Int
	{
		let cell = SGCell(column, row)
		return layer.cellExists(cell) ? layer.elevationAt(cell) : 0
	}

	public override func render(_ layer: SGTileLayer, _ renderer: SGRenderer, _ visible: CGRect)
	{
		floor.renderTiles(layer, renderer, visible)
		layer.groundPainter?(layer, renderer)

		let tallest = layer.maxElevation
		if tallest == 0 && layer.actors.isEmpty { return }

		let tw = layer.tileScreenWidth
		let th = layer.tileScreenHeight
		guard tw > 0, th > 0 else { return }

		//O ponto de fuga acompanha o alvo ONDE ELE E DESENHADO (interpolado
		//entre dois passos), senao os predios andam em degraus enquanto o
		//chao e o ator deslizam
		let cam = cameraTarget?.interpolatedTransform(renderer.interpolation).position
			?? cameraCenter ?? SGVector2D(Double(visible.midX), Double(visible.midY))
		camera = cam
		collectBuildings(layer, visible, cam, tallest, tw, th)
		orderActors(layer)

		let actors = layer.actors
		var b = 0
		var a = 0
		while b < buildings.count || a < actorOrder.count
		{
			let drawActor: Bool
			if a >= actorOrder.count
			{
				drawActor = false
			}
			else if b >= buildings.count
			{
				drawActor = true
			}
			else
			{
				//O mais distante dos dois primeiro; um ator tao longe quanto um
				//predio vai antes dele
				drawActor = actorDepths[actorOrder[a]] <= buildings[b].depth
			}

			if drawActor
			{
				actors[actorOrder[a]].render(renderer)
				a += 1
			}
			else
			{
				drawBuilding(layer, renderer, buildings[b], cam, tw, th)
				b += 1
			}
		}
	}

	private func collectBuildings(_ layer: SGTileLayer, _ visible: CGRect, _ cam: SGVector2D,
	                              _ tallest: Int, _ tw: Double, _ th: Double)
	{
		buildings.removeAll(keepingCapacity: true)
		if tallest == 0 { return }

		//Com a camera dentro da area visivel, a base de um predio fora da tela
		//se projeta mais para fora ainda: bastam as bases que tocam a area. Com
		//a camera fora, uma base aparece quando alguma projecao entre 1 e o
		//topo cai dentro: varre a uniao da area com a copia encolhida.
		var scan = visible
		let cameraInside = cam.x >= Double(visible.minX) && cam.x < Double(visible.maxX)
			&& cam.y >= Double(visible.minY) && cam.y < Double(visible.maxY)
		if !cameraInside
		{
			let s = 1.0 + perspective * Double(tallest)
			let shrunk = CGRect(x: cam.x + (Double(visible.minX) - cam.x) / s,
			                    y: cam.y + (Double(visible.minY) - cam.y) / s,
			                    width: Double(visible.width) / s, height: Double(visible.height) / s)
			scan = visible.union(shrunk)
		}

		let scroll = layer.drawScroll
		let map = layer.map
		guard let columnRange = SGOrthoProjection.cellRange(Double(scan.minX), Double(scan.maxX), offset: scroll.x, size: tw,
		                                                    count: map.columns, wraps: layer.wrapX),
		      let rowRange = SGOrthoProjection.cellRange(Double(scan.minY), Double(scan.maxY), offset: scroll.y, size: th,
		                                                 count: map.rows, wraps: layer.wrapY)
		else
		{
			return
		}

		for row in rowRange
		{
			let cy = scroll.y + (Double(row) + 0.5) * th
			let dy = cy - cam.y
			for column in columnRange
			{
				let height = layer.elevationAt(SGCell(column, row))
				if height <= 0 { continue }
				let cx = scroll.x + (Double(column) + 0.5) * tw
				let dx = cx - cam.x
				buildings.append(Building(column: column, row: row, height: height,
				                          depth: SGTopDownProjection.depth(dx, dy)))
			}
		}

		//Do mais distante ao mais proximo; empates na ordem da grade
		buildings.sort
		{
			if $0.depth != $1.depth { return $0.depth < $1.depth }
			return $0.row != $1.row ? $0.row < $1.row : $0.column < $1.column
		}
	}

	private func orderActors(_ layer: SGTileLayer)
	{
		let actors = layer.actors
		actorDepths = actors.map { actorDepth(layer, $0) }
		actorOrder = Array(actors.indices)
		if actors.count > 1
		{
			actorOrder.sort
			{
				actorDepths[$0] != actorDepths[$1] ? actorDepths[$0] < actorDepths[$1] : $0 < $1
			}
		}
	}

	private func drawBuilding(_ layer: SGTileLayer, _ renderer: SGRenderer, _ building: Building,
	                          _ cam: SGVector2D, _ tw: Double, _ th: Double)
	{
		let column = building.column
		let row = building.row
		let height = building.height
		let roof = layer.map.get(column, row)
		let wall = wallFrameForRoof(roof)
		let scroll = layer.drawScroll
		let x = scroll.x + Double(column) * tw
		let y = scroll.y + Double(row) * th

		if wall >= 0
		{
			drawWalls(layer, renderer, wall, x, y, tw, th, height, column, row, cam)
		}

		if roof >= 0
		{
			let scale = 1.0 + perspective * Double(height)
			let rx = cam.x + (x - cam.x) * scale
			let ry = cam.y + (y - cam.y) * scale
			layer.drawTile(renderer, roof, CGRect(x: rx, y: ry, width: tw * scale, height: th * scale))
		}
	}

	// swiftlint:disable:next function_parameter_count
	private func drawWalls(_ layer: SGTileLayer, _ renderer: SGRenderer, _ wall: Int,
	                       _ x: Double, _ y: Double, _ tw: Double, _ th: Double,
	                       _ height: Int, _ column: Int, _ row: Int, _ cam: SGVector2D)
	{
		//-1 face oeste, 1 face leste, 0 nenhuma
		let sideDx: Int
		let sideNeighbour: Int
		if cam.x < x
		{
			sideDx = -1
			sideNeighbour = SGTopDownProjection.neighbourHeight(layer, column - 1, row)
		}
		else if cam.x > x + tw
		{
			sideDx = 1
			sideNeighbour = SGTopDownProjection.neighbourHeight(layer, column + 1, row)
		}
		else
		{
			sideDx = 0
			sideNeighbour = height
		}

		//-1 face norte, 1 face sul, 0 nenhuma
		let frontDy: Int
		let frontNeighbour: Int
		if cam.y < y
		{
			frontDy = -1
			frontNeighbour = SGTopDownProjection.neighbourHeight(layer, column, row - 1)
		}
		else if cam.y > y + th
		{
			frontDy = 1
			frontNeighbour = SGTopDownProjection.neighbourHeight(layer, column, row + 1)
		}
		else
		{
			frontDy = 0
			frontNeighbour = height
		}

		let drawSide = sideDx != 0 && sideNeighbour < height
		let drawFront = frontDy != 0 && frontNeighbour < height
		if !drawSide && !drawFront { return }

		//O canto mais proximo da camera, comum as duas faces
		let nearX = sideDx > 0 ? x + tw : x
		let nearY = frontDy > 0 ? y + th : y
		let near = SGVector2D(nearX, nearY)
		let sideFar = SGVector2D(nearX, frontDy > 0 ? y : y + th)
		let frontFar = SGVector2D(sideDx > 0 ? x : x + tw, nearY)
		let top = 1.0 + perspective * Double(height)

		func project(_ p: SGVector2D, _ s: Double) -> SGVector2D
		{
			return SGVector2D(cam.x + (p.x - cam.x) * s, cam.y + (p.y - cam.y) * s)
		}

		if drawSide && drawFront
		{
			renderer.pushClipPolygon([sideFar, near, frontFar, project(frontFar, top), project(near, top), project(sideFar, top)])
		}
		else if drawSide
		{
			renderer.pushClipPolygon([near, sideFar, project(sideFar, top), project(near, top)])
		}
		else
		{
			renderer.pushClipPolygon([near, frontFar, project(frontFar, top), project(near, top)])
		}

		//A textura da parede corre de cima para baixo numa face vertical e da
		//esquerda para a direita numa horizontal, seja qual for a ancora
		let source = layer.tileset.frameRect(wall)
		if drawSide
		{
			drawFace(layer, renderer, source, SGVector2D(nearX, y), SGVector2D(nearX, y + th),
			         height, sideNeighbour, project, anchorAtLast: nearY != y)
		}
		if drawFront
		{
			drawFace(layer, renderer, source, SGVector2D(x, nearY), SGVector2D(x + tw, nearY),
			         height, frontNeighbour, project, anchorAtLast: nearX != x)
		}
		renderer.pop()
	}

	// swiftlint:disable:next function_parameter_count
	private func drawFace(_ layer: SGTileLayer, _ renderer: SGRenderer, _ source: CGRect,
	                      _ first: SGVector2D, _ last: SGVector2D, _ height: Int, _ neighbour: Int,
	                      _ project: (SGVector2D, Double) -> SGVector2D, anchorAtLast: Bool)
	{
		var floor = max(0, neighbour)
		while floor < height
		{
			let lower = 1.0 + perspective * Double(floor)
			let upper = 1.0 + perspective * Double(floor + 1)
			let edge = project(last, upper) - project(first, upper)
			let anchor = anchorAtLast ? last : first
			let base = project(anchor, lower)
			let rise = project(anchor, upper) - base
			renderer.drawImageParallelogram(layer.tileset.texture, source: source,
			                                origin: anchorAtLast ? base - edge : base,
			                                edge: edge, rise: rise, opacity: layer.opacity)
			floor += 1
		}
	}
}

//Mapa, folha, projecoes e camada de tiles, mais os TRES goldens de tiles do
//motor Dart (ortho com wrap, iso com elevacao e ator, top-down com predios e
//atores), reproduzidos chamada por chamada: se passam byte a byte, as duas
//engines desenham tiles igual.

import CoreGraphics
import XCTest
@testable import SGames2D
import SGames2DTesting

final class TileTests: XCTestCase
{
	private func frame(_ width: Double, _ height: Double) -> SGRecordingRenderer
	{
		let renderer = SGRecordingRenderer()
		let vp = SGViewport(designSize: CGSize(width: width, height: height), screenSize: CGSize(width: width, height: height))
		renderer.begin(viewport: vp, clearColor: SGColor(argb: 0xFF101010))
		return renderer
	}

	private func sheet(_ id: String, _ w: Int, _ h: Int, rows: Int, columns: Int) -> SGSpriteSheet
	{
		return SGSpriteSheet(SGImageManager.placeholder(width: w, height: h, id: id), rows: rows, columns: columns)
	}

	// ---- mapa e folha --------------------------------------------------------------

	func testMapaDaAVoltaEVersiona()
	{
		let map = SGTileMap(columns: 3, rows: 2, fill: 0)
		XCTAssertEqual(map.version, 0)
		map.set(-1, 0, 5)
		XCTAssertEqual(map.get(2, 0), 5, "coluna -1 e a ultima")
		XCTAssertEqual(map.get(2, 2), 5, "linha 2 e a linha 0")
		XCTAssertEqual(map.version, 1)
		XCTAssertEqual(map.maxValue, 5)
		map.fillRect(column: 0, row: 0, width: 2, height: 1, 9)
		XCTAssertEqual(map.maxValue, 9)
		XCTAssertEqual(map.transposed().get(0, 2), 5)
		XCTAssertEqual(map.filledCount, 6)
	}

	func testFolhaRecortaQuadros()
	{
		let s = sheet("t", 64, 64, rows: 2, columns: 2)
		XCTAssertEqual(s.frameCount, 4)
		XCTAssertEqual(s.frameRect(3), CGRect(x: 32, y: 32, width: 32, height: 32))
		XCTAssertEqual(s.frameRect(99), CGRect(x: 32, y: 32, width: 32, height: 32), "indice fora e o ultimo")
	}

	// ---- projecoes ---------------------------------------------------------------------

	func testOrthoCelulaEPontoVaoEVoltam()
	{
		let layer = SGTileLayer(map: SGTileMap(columns: 4, rows: 4, fill: 0), tileset: sheet("t", 64, 64, rows: 2, columns: 2), zoom: 2)
		layer.scroll = SGVector2D(10, -5)
		let p = layer.cellToLocal(2, 3)
		XCTAssertEqual(p, SGVector2D(10 + 2 * 64, -5 + 3 * 64))
		XCTAssertEqual(layer.localToCell(p + SGVector2D(1, 1)), SGCell(2, 3))
		XCTAssertNotNil(layer.pickCell(SGVector2D(-100, -100)), "com wrap toda celula existe")
		layer.wrap = false
		XCTAssertNil(layer.pickCell(SGVector2D(-100, -100)), "sem wrap, fora do mapa nao ha celula")
	}

	func testOrthoNormalizaOScrollNumPeriodo()
	{
		let layer = SGTileLayer(map: SGTileMap(columns: 3, rows: 2, fill: 0), tileset: sheet("t", 64, 64, rows: 2, columns: 2))
		let n = layer.projection.normalizeScroll(layer, SGVector2D(-10, 130))
		XCTAssertEqual(n.x, 86, accuracy: 1e-9, "periodo 96: -10 -> 86")
		XCTAssertEqual(n.y, 2, accuracy: 1e-9, "periodo 64: 130 -> 2")
		layer.wrapY = false
		XCTAssertEqual(layer.projection.normalizeScroll(layer, SGVector2D(0, 130)).y, 130)
	}

	func testIsoCelulaEPontoVaoEVoltam()
	{
		let layer = SGTileLayer(map: SGTileMap(columns: 5, rows: 5, fill: 0), tileset: sheet("t", 128, 128, rows: 1, columns: 1),
		                        projection: SGIsoProjection())
		let p = layer.cellToLocal(2, 3)
		XCTAssertEqual(p, SGVector2D(-64, 160))
		XCTAssertEqual(layer.localToCell(p + SGVector2D(64, 32)), SGCell(2, 3), "o centro do losango")
	}

	func testPickCellRespeitaAElevacao()
	{
		let layer = SGTileLayer(map: SGTileMap(columns: 3, rows: 3, fill: 0), tileset: sheet("t", 64, 64, rows: 1, columns: 1),
		                        projection: SGIsoProjection(), wrap: false)
		let elevation = SGTileMap(columns: 3, rows: 3, fill: 0)
		elevation.set(1, 1, 1)
		layer.elevation = elevation
		XCTAssertEqual(layer.maxElevation, 1)
		//O topo do bloco (1,1) fica um blockRise acima do losango; um ponto ali
		//pertence a (1,1), nao a celula "de baixo"
		let top = layer.cellToLocal(1, 1) + SGVector2D(32, 16) - SGVector2D(0, layer.blockRise)
		XCTAssertEqual(layer.pickCell(top), SGCell(1, 1))
		XCTAssertTrue(layer.isBlockedAt(layer.cellToLocal(1, 1) + SGVector2D(32, 16)))
	}

	func testCelulasQueUmaCaixaToca()
	{
		let layer = SGTileLayer(map: SGTileMap(columns: 4, rows: 4, fill: 0), tileset: sheet("t", 64, 64, rows: 2, columns: 2), wrap: false)
		let cells = layer.cellsOverlapping(SGAabb(31, 31, 64, 64))
		XCTAssertEqual(cells, [SGCell(0, 0), SGCell(1, 0), SGCell(0, 1), SGCell(1, 1)], "a borda exata em 64 nao entra na celula 2")
		layer.map.set(1, 1, SGTileMap.empty)
		XCTAssertTrue(layer.overlapsBox(SGAabb(31, 31, 64, 64)))
		XCTAssertFalse(layer.overlapsBox(SGAabb(40, 40, 60, 60)), "so a celula (1,1), vazia")
		XCTAssertTrue(layer.overlapsBox(SGAabb(0, 0, 10, 10)) { $0 == 0 })
		XCTAssertFalse(layer.overlapsBox(SGAabb(0, 0, 10, 10)) { $0 == 7 })
	}

	// ---- goldens do Dart ---------------------------------------------------------------

	func testGoldenOrthoComWrapDoMotorDart()
	{
		let map = SGTileMap(columns: 3, rows: 2, fill: 0)
		map.set(1, 0, 1)
		map.set(2, 1, 2)
		map.set(0, 1, 3)
		let layer = SGTileLayer(map: map, tileset: sheet("tiles", 64, 64, rows: 2, columns: 2), zoom: 1.5)
		layer.seamInset = 0.5   //o inset do canvas linear do Dart
		layer.scroll = SGVector2D(-20, 130)
		layer.opacity = 0.75

		let r = frame(200, 150)
		r.pushTransform(translation: SGVector2D(10, 5))
		layer.render(r)
		r.pop()
		r.end()
		XCTAssertEqual(r.depth, 0)
		expectDrawList(r, "dart_ortho_layer_wrapped")
	}

	func testGoldenIsoComElevacaoEAtorDoMotorDart()
	{
		let map = SGTileMap(columns: 5, rows: 5, fill: 0)
		map.set(2, 2, 3)
		map.set(4, 0, 7)
		let elevation = SGTileMap(columns: 5, rows: 5, fill: 0)
		elevation.set(1, 1, 2)
		elevation.set(3, 3, 1)

		let layer = SGTileLayer(map: map, tileset: sheet("cubes", 640, 512, rows: 4, columns: 5),
		                        projection: SGIsoProjection(), wrap: false)
		layer.seamInset = 0.5
		layer.elevation = elevation
		layer.elevationFillFrame = 14
		layer.scroll = SGVector2D(600, 100)

		let actor = SGSprite(image: SGImageManager.placeholder(width: 64, height: 128, id: "actor"), lines: 2, columns: 2)
		actor.anchor = SGVector2D(0.5, 1)
		actor.frame = 1
		actor.position = layer.cellToLocal(2, 3) + SGVector2D(layer.tileScreenWidth / 2, layer.blockRise / 2)
		layer.actors.append(actor)

		let r = frame(1280, 720)
		layer.render(r)
		r.end()
		XCTAssertEqual(r.depth, 0)
		expectDrawList(r, "dart_iso_layer_elevation_actor")
	}

	func testGoldenTopDownComPrediosEAtoresDoMotorDart()
	{
		let storeys = SGTileMap(columns: 8, rows: 8, fill: 0)
		storeys.fillRect(column: 1, row: 1, width: 2, height: 2, 3)
		storeys.set(5, 5, 1)

		let layer = SGTileLayer(map: SGTileMap(columns: 8, rows: 8, fill: 1), tileset: sheet("city", 128, 128, rows: 4, columns: 4),
		                        projection: SGTopDownProjection(perspective: 0.15, wallFrame: 2, cameraCenter: SGVector2D(140, 120)),
		                        wrap: false)
		layer.seamInset = 0.5
		layer.elevation = storeys
		layer.map.set(1, 1, 8)
		layer.map.set(2, 1, 8)
		layer.map.set(1, 2, 8)
		layer.map.set(2, 2, 8)
		layer.map.set(5, 5, 9)

		let car = SGSprite(image: SGImageManager.placeholder(width: 16, height: 24, id: "car"))
		car.rotation = 0.5
		car.position = SGVector2D(140, 120)
		let walker = SGSprite(image: SGImageManager.placeholder(width: 8, height: 8, id: "walker"))
		walker.position = SGVector2D(60, 60)
		walker.setMirror(true)
		layer.actors.append(contentsOf: [car, walker])

		let r = frame(320, 240)
		layer.render(r)
		r.end()
		XCTAssertEqual(r.depth, 0)
		expectDrawList(r, "dart_topdown_layer_buildings_actors")
	}

	// ---- interpolacao, wrap e cull ---------------------------------------------------------

	func testScrollInterpoladoNaoAtravessaACosturaDoWrap()
	{
		//Periodo vertical 128: o passo leva o scroll de 120 a 136, que dobra em 8.
		//O quadro no meio do passo desenha em 128 (= 0), nunca em 64
		let layer = SGTileLayer(map: SGTileMap(columns: 3, rows: 2, fill: 0), tileset: sheet("t", 64, 64, rows: 2, columns: 2))
		layer.scroll = SGVector2D(0, 120)
		layer.scrollSpeed = SGVector2D(0, 16)
		layer.update(1)
		XCTAssertEqual(layer.scroll.y, 8, accuracy: 1e-9)

		let r = frame(200, 150)
		r.interpolation = 0.5
		layer.render(r)
		r.end()
		XCTAssertEqual(layer.drawScroll.y, 128, accuracy: 1e-9)

		//Sem dar a volta, a interpolacao continua a de sempre
		layer.scroll = SGVector2D(0, 10)
		layer.update(1)
		r.interpolation = 0.25
		layer.render(r)
		XCTAssertEqual(layer.drawScroll.y, 14, accuracy: 1e-9)
	}

	func testIsoNormalizaOScrollNaRede()
	{
		//Uma volta em colunas desloca (5*64, 5*32): 330,165 e 10,5 mais uma volta
		let layer = SGTileLayer(map: SGTileMap(columns: 5, rows: 5, fill: 0), tileset: sheet("t", 128, 128, rows: 1, columns: 1),
		                        projection: SGIsoProjection(), wrap: true)
		let n = layer.projection.normalizeScroll(layer, SGVector2D(330, 165))
		XCTAssertEqual(n.x, 10, accuracy: 1e-9)
		XCTAssertEqual(n.y, 5, accuracy: 1e-9)
		let d = layer.projection.wrapScrollDelta(layer, SGVector2D(-310, -155))
		XCTAssertEqual(d.x, 10, accuracy: 1e-9, "o delta mais curto e uma volta a frente")
		XCTAssertEqual(d.y, 5, accuracy: 1e-9)
	}

	func testIsoETopDownNascemSemWrapEOrthoComWrap()
	{
		let t = sheet("t", 64, 64, rows: 1, columns: 1)
		XCTAssertTrue(SGTileLayer(map: SGTileMap(columns: 2, rows: 2), tileset: t).wrap)
		XCTAssertFalse(SGTileLayer(map: SGTileMap(columns: 2, rows: 2), tileset: t, projection: SGIsoProjection()).wrap)
		XCTAssertFalse(SGTileLayer(map: SGTileMap(columns: 2, rows: 2), tileset: t, projection: SGTopDownProjection()).wrap)
	}

	func testCullIlimitadoDesenhaUmPeriodoSo()
	{
		//Um no com escala zero acima da camada deixa o cull infinito; uma
		//camada com wrap nao pode varrer o infinito: desenha o mapa uma vez
		let t = sheet("t", 64, 64, rows: 1, columns: 1)
		let storeys = SGTileMap(columns: 3, rows: 2, fill: 1)
		let projections: [SGTileProjection] = [SGOrthoProjection(), SGIsoProjection(), SGTopDownProjection(wallFrame: 0)]
		for projection in projections
		{
			let layer = SGTileLayer(map: SGTileMap(columns: 3, rows: 2, fill: 0), tileset: t, projection: projection, wrap: true)
			layer.elevation = storeys
			let r = frame(200, 150)
			r.pushTransform(translation: .zero, rotation: 0, scale: .zero)
			XCTAssertTrue(r.cullRect.isUnbounded)
			layer.render(r)
			r.pop()
			r.end()
			let expected = projection is SGTopDownProjection ? 12 : 6   //chao + telhados
			XCTAssertEqual(r.ofKind(.imageRect).count, expected, "\(type(of: projection))")
		}
	}

	func testTopDownProjetaAPartirDoAlvoInterpolado()
	{
		let storeys = SGTileMap(columns: 8, rows: 8, fill: 0)
		storeys.set(5, 5, 1)
		let projection = SGTopDownProjection(perspective: 0.15, wallFrame: -1)
		let layer = SGTileLayer(map: SGTileMap(columns: 8, rows: 8, fill: 1), tileset: sheet("city", 128, 128, rows: 4, columns: 4),
		                        projection: projection, wrap: false)
		layer.elevation = storeys

		let car = SGSprite(image: SGImageManager.placeholder(width: 16, height: 24, id: "car"))
		car.position = SGVector2D(100, 100)
		car.update(0)   //guarda o passo anterior
		car.position = SGVector2D(200, 200)
		layer.actors.append(car)
		projection.cameraTarget = car

		let r = frame(320, 240)
		r.interpolation = 0.5
		layer.render(r)
		r.end()

		//O telhado de (5,5) com a camera em (150,150): 150 + (160 - 150) * 1.15 = 161.5
		let roof = r.ofKind(.imageRect).last
		XCTAssertNotNil(roof)
		XCTAssertTrue(roof?.arguments.contains("dst=[161.5 161.5") == true, roof?.arguments ?? "sem telhado")
	}

	// ---- API herdada -------------------------------------------------------------------

	func testFabricasHerdadasConstroemACamadaUnificada()
	{
		let level = SGLevel()
		let engine = SGEngine(width: 320, height: 180, offscreen: true)
		level.setGameManager(engine)
		let layer = level.createTopDownLayer(URL(fileURLWithPath: "/dev/null/nao-existe.png"),
		                                     SGVector2D(4, 3), SGVector2D(32, 32), true)
		XCTAssertTrue(layer.projection is SGTopDownProjection)
		XCTAssertEqual(layer.getLayerSize(), SGVector2D(4, 3))
		layer.setFrameIndexByCell(1, 1, 5)
		layer.setHeightByCell(1, 1, 2)
		layer.setWallFrameIndex(3)
		XCTAssertEqual(layer.getFrameIndexByCell(1, 1), 5)
		XCTAssertEqual(layer.getHeightAt(40, 40), 2)
		XCTAssertTrue(layer.isWallAt(40, 40))
		XCTAssertEqual(layer.getFrameIndexByCell(9, 9), SGTileMap.empty, "fora de um mapa sem wrap")
		XCTAssertEqual(level.vetLayers.count, 1)
	}
}

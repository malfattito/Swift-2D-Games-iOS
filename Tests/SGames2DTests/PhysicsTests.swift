//Colisao (caixa, circulo, grade uniforme), corpos (rigido, plataforma), A*,
//pool e emissor de particulas, barramento de eventos e o importador Tiled.

import CoreGraphics
import XCTest
@testable import SGames2D
import SGames2DTesting

final class PhysicsTests: XCTestCase
{
	// ---- colisao ------------------------------------------------------------------

	func testCaixaSobrepoeContemEIntersecta()
	{
		let a = SGAabb(0, 0, 10, 10)
		let b = SGAabb(5, 3, 20, 20)
		XCTAssertTrue(a.overlaps(b))
		XCTAssertFalse(a.overlaps(SGAabb(10, 0, 20, 10)), "encostar nao e sobrepor")
		XCTAssertTrue(a.contains(SGVector2D(9.9, 0)))
		XCTAssertFalse(a.contains(SGVector2D(10, 0)))
		XCTAssertEqual(a.intersection(b), SGAabb(5, 3, 10, 10))
		XCTAssertEqual(a.union(b), SGAabb(0, 0, 20, 20))
		XCTAssertEqual(a.separation(from: b), SGVector2D(-5, 0), "empurra para a esquerda no eixo menor (5 < 7)")
		XCTAssertEqual(SGAabb(0, 0, 10, 10).separation(from: SGAabb(0, 8, 10, 30)), SGVector2D(0, -2))
	}

	func testCirculoContraCirculoECaixa()
	{
		let c = SGCircle(center: SGVector2D(0, 0), radius: 5)
		XCTAssertTrue(c.overlaps(SGCircle(center: SGVector2D(9, 0), radius: 5)))
		XCTAssertFalse(c.overlaps(SGCircle(center: SGVector2D(10, 0), radius: 5)))
		XCTAssertTrue(c.overlaps(SGAabb(4, -1, 20, 1)))
		XCTAssertFalse(c.overlaps(SGAabb(4, 4, 20, 20)), "o canto fica a 5.66")
		XCTAssertEqual(c.bounds, SGAabb(-5, -5, 5, 5))
	}

	func testGradeUniformeDevolveSoOsVizinhosSemRepetir()
	{
		let grid = SGUniformGrid<String>(cellSize: 10)
		grid.insert("a", SGAabb(0, 0, 25, 5))     //tres celulas em x
		grid.insert("b", SGAabb(50, 50, 55, 55))
		grid.insert("c", SGAabb(12, 2, 14, 4))

		var result: [String] = []
		grid.query(SGAabb(0, 0, 30, 5), into: &result)
		XCTAssertEqual(result.sorted(), ["a", "c"])
		XCTAssertEqual(result.count, 2, "a esta em 3 celulas mas sai uma vez")
		grid.query(SGAabb(48, 48, 52, 52), into: &result)
		XCTAssertEqual(result, ["b"])
		grid.clear()
		XCTAssertEqual(grid.query(SGAabb(0, 0, 100, 100)).count, 0)
	}

	// ---- corpos ---------------------------------------------------------------------

	func testCorpoRigidoComArrastoIndependenteDaTaxa()
	{
		func run(_ dt: Double, _ steps: Int) -> Double
		{
			let node = SGNode()
			let body = SGRigidBody(velocity: SGVector2D(100, 0), drag: 2)
			node.addBehavior(body)
			for _ in 0 ..< steps { node.update(dt) }
			return body.velocity.x
		}
		XCTAssertEqual(run(1.0 / 30.0, 30), run(1.0 / 120.0, 120), accuracy: 0.05, "um segundo de arrasto e igual")
		XCTAssertEqual(run(1.0 / 60.0, 60), 100 * exp(-2), accuracy: 0.05)

		let node = SGNode()
		let body = SGRigidBody(gravity: SGVector2D(0, 10), maxSpeed: 5)
		node.addBehavior(body)
		node.update(1)
		XCTAssertEqual(body.velocity.y, 5, "limitado pela velocidade maxima")
		body.applyImpulse(SGVector2D(-3, 0))
		XCTAssertEqual(body.velocity.x, -3)
	}

	private struct Rig
	{
		let layer: SGTileLayer
		let node: SGNode
		let body: SGPlatformerBody
	}

	private func platform() -> Rig
	{
		//Chao na linha 5, uma plataforma de um tile em (3, 2), parede na coluna 6
		let map = SGTileMap(columns: 8, rows: 6)
		for c in 0 ..< 8 { map.set(c, 5, 0) }
		map.set(3, 2, 0)
		for r in 0 ..< 6 { map.set(6, r, 0) }
		let layer = SGTileLayer(map: map, tileset: SGSpriteSheet(SGImageManager.placeholder(width: 32, height: 32, id: "t")), wrap: false)
		let node = SGNode()
		let body = SGPlatformerBody(layer: layer, hitbox: SGAabb(-8, -16, 8, 16), gravity: 1000, maxFallSpeed: 4000)
		node.addBehavior(body)
		return Rig(layer: layer, node: node, body: body)
	}

	func testCorpoDePlataformaPousaNoChaoEPula()
	{
		let rig = platform()
		let node = rig.node
		let body = rig.body
		node.position = SGVector2D(40, 100)
		var landed = 0
		body.onLanded = { landed += 1 }
		for _ in 0 ..< 60 { node.update(1.0 / 60.0) }
		XCTAssertTrue(body.isGrounded)
		XCTAssertEqual(node.position.y, 160 - 16, accuracy: 1e-9, "os pes no topo do chao (linha 5 = y 160)")
		XCTAssertEqual(body.velocity.y, 0)
		XCTAssertEqual(landed, 1)

		XCTAssertTrue(body.jump(300))
		XCTAssertFalse(body.jump(300), "so pula do chao")
		node.update(1.0 / 60.0)
		XCTAssertTrue(body.isRising)
		XCTAssertLessThan(node.position.y, 144)
	}

	func testQuedaRapidaNaoAtravessaPlataformaDeUmTile()
	{
		let rig = platform()
		let node = rig.node
		let body = rig.body
		//Acima da plataforma (3,2): x 96..128, y 64..96. Cai a 4000 px/s: 66 px por passo
		node.position = SGVector2D(112, 40)
		body.velocity = SGVector2D(0, 4000)
		node.update(1.0 / 60.0)
		XCTAssertTrue(body.isGrounded)
		XCTAssertEqual(node.position.y, 64 - 16, accuracy: 1e-9, "parou em cima do tile, nao passou por ele")
	}

	func testParedeParaOCorpoEAvisaOLado()
	{
		let rig = platform()
		let node = rig.node
		let body = rig.body
		node.position = SGVector2D(150, 160 - 16)
		for _ in 0 ..< 5 { node.update(1.0 / 60.0) }
		var side = 0
		body.onWall = { side = $0 }
		body.moveHorizontal(3000)
		node.update(1.0 / 60.0)
		XCTAssertEqual(side, 1)
		XCTAssertEqual(node.position.x, 192 - 8, accuracy: 1e-9, "encostado na parede da coluna 6 (x 192)")
		XCTAssertEqual(body.velocity.x, 0)
	}

	// ---- A* ---------------------------------------------------------------------------

	func testAEstrelaContornaUmMuroSemCortarCanto()
	{
		//Muro vertical na coluna 2, linhas 0..3, num grid 5x5
		let blocked: Set<SGCell> = [SGCell(2, 0), SGCell(2, 1), SGCell(2, 2), SGCell(2, 3)]
		let finder = SGGridPathfinder(columns: 5, rows: 5, diagonals: false) { c, r in !blocked.contains(SGCell(c, r)) }
		let path = finder.find(from: SGCell(0, 0), to: SGCell(4, 0))
		XCTAssertEqual(path.last, SGCell(4, 0))
		XCTAssertEqual(path.count, 12, "desce ate a linha 4, cruza e sobe")
		XCTAssertTrue(path.allSatisfy { !blocked.contains($0) })

		let diagonal = SGGridPathfinder(columns: 5, rows: 5, diagonals: true) { c, r in !blocked.contains(SGCell(c, r)) }
		let dpath = diagonal.find(from: SGCell(0, 0), to: SGCell(4, 0))
		XCTAssertLessThan(dpath.count, path.count)
		XCTAssertTrue(dpath.allSatisfy { !blocked.contains($0) })

		XCTAssertTrue(finder.find(from: SGCell(0, 0), to: SGCell(2, 0)).isEmpty, "alvo bloqueado")
		XCTAssertTrue(finder.find(from: SGCell(0, 0), to: SGCell(0, 0)).isEmpty)
		XCTAssertTrue(finder.find(from: SGCell(-1, 0), to: SGCell(0, 0)).isEmpty)
	}

	func testAEstelaComTetoDeExpansoesDesiste()
	{
		let finder = SGGridPathfinder(columns: 50, rows: 50, maxExpansions: 10) { _, _ in true }
		XCTAssertTrue(finder.find(from: SGCell(0, 0), to: SGCell(49, 49)).isEmpty)
	}

	// ---- particulas e pool ----------------------------------------------------------

	func testPoolReciclaObjetos()
	{
		final class Item { var n = 0 }
		var created = 0
		let pool = SGObjectPool<Item>(preallocate: 1, reset: { $0.n = 0 }, create: { created += 1; return Item() })
		XCTAssertEqual(created, 1)
		let a = pool.acquire()
		a.n = 5
		let b = pool.acquire()
		XCTAssertEqual(created, 2)
		XCTAssertEqual(pool.activeCount, 2)
		pool.release(a)
		XCTAssertEqual(pool.freeCount, 1)
		let c = pool.acquire()
		XCTAssertTrue(c === a, "reaproveitado")
		XCTAssertEqual(c.n, 0, "zerado pelo reset")
		XCTAssertFalse(b === c)
		pool.releaseAll()
		XCTAssertEqual(pool.activeCount, 0)
	}

	func testEmissorEDeterministicoERespeitaOOrcamento()
	{
		let e1 = SGParticleEmitter(maxParticles: 50, emitting: false, seed: 7)
		let e2 = SGParticleEmitter(maxParticles: 50, emitting: false, seed: 7)
		e1.burst(10)
		e2.burst(10)
		XCTAssertEqual(e1.aliveCount, 10)
		XCTAssertEqual(e1.allParticles.filter { $0.isAlive }.map { $0.vx }, e2.allParticles.filter { $0.isAlive }.map { $0.vx })

		e1.budget = 0.5
		e1.burst(10)
		XCTAssertEqual(e1.aliveCount, 15)

		let r = SGRecordingRenderer()
		r.begin(viewport: SGViewport(screenSize: CGSize(width: 100, height: 100)), clearColor: .black)
		e1.render(r)
		r.end()
		XCTAssertEqual(r.ofKind(.circle).count, 15)

		for _ in 0 ..< 200 { e1.update(1.0 / 60.0) }
		XCTAssertEqual(e1.aliveCount, 0, "todas morrem em ate 1 s")

		let flow = SGParticleEmitter(maxParticles: 5, emissionRate: 60, seed: 1)
		flow.update(1.0 / 60.0)
		XCTAssertEqual(flow.aliveCount, 1)
		for _ in 0 ..< 10 { flow.update(1.0 / 60.0) }
		XCTAssertEqual(flow.aliveCount, 5, "limitado ao maximo")
	}

	// ---- eventos --------------------------------------------------------------------

	func testBarramentoDespachaPorTipoESubtipo()
	{
		class Evento { }
		final class Dano: Evento { let quanto: Int; init(_ q: Int) { quanto = q } }

		let bus = SGEventBus()
		var eventos = 0
		var danos = 0
		let sub = bus.on(Evento.self) { _ in eventos += 1 }
		_ = bus.on(Dano.self) { danos += $0.quanto }

		bus.emit(Dano(3))
		XCTAssertEqual(danos, 3)
		XCTAssertEqual(eventos, 0, "registrado para o tipo base: nao ve o subtipo emitido como Dano")

		let base: Evento = Dano(4)
		bus.emit(base)
		XCTAssertEqual(danos, 7, "emitido pelo tipo estatico base, o handler do dinamico tambem recebe")
		XCTAssertEqual(eventos, 1)

		sub.cancel()
		bus.emit(Evento())
		XCTAssertEqual(eventos, 1)
		XCTAssertFalse(sub.isActive)
	}

	// ---- Tiled ------------------------------------------------------------------------

	func testImportadorTiledLeCamadasEObjetos() throws
	{
		let json = """
		{"width": 3, "height": 2, "tilewidth": 16, "tileheight": 16,
		 "tilesets": [{"firstgid": 1, "name": "tiles"}],
		 "layers": [
		   {"type": "tilelayer", "name": "chao", "width": 3, "height": 2, "data": [1, 2, 0, 0, 3, 1],
		    "properties": [{"name": "solido", "type": "bool", "value": true}]},
		   {"type": "objectgroup", "name": "spawns", "objects": [
		      {"id": 7, "name": "jogador", "type": "spawn", "x": 8.5, "y": 20, "width": 16, "height": 16,
		       "properties": [{"name": "vidas", "type": "int", "value": 3}]}]}
		 ]}
		"""
		let map = try SGTiledMapLoader.load(Data(json.utf8))
		XCTAssertEqual(map.columns, 3)
		XCTAssertEqual(map.tileWidth, 16)
		let chao = try XCTUnwrap(map.layer(named: "chao"))
		XCTAssertEqual(chao.map.get(0, 0), 0, "gid 1 - firstgid 1")
		XCTAssertEqual(chao.map.get(1, 0), 1)
		XCTAssertEqual(chao.map.get(2, 0), SGTileMap.empty, "gid 0 e vazio")
		XCTAssertEqual(chao.map.get(1, 1), 2)
		XCTAssertEqual(chao.properties["solido"] as? Bool, true)
		let spawn = try XCTUnwrap(map.objects(named: "spawns").first)
		XCTAssertEqual(spawn.name, "jogador")
		XCTAssertEqual(spawn.type, "spawn")
		XCTAssertEqual(spawn.bounds, SGAabb(8.5, 20, 24.5, 36))
		XCTAssertEqual(spawn.properties["vidas"] as? Int, 3)
		XCTAssertThrowsError(try SGTiledMapLoader.load(Data("[]".utf8)))
	}
}

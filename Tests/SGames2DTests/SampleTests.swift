//Testes das modalidades da amostra (menu + quatro jogos), headless: o
//acelerometro e simulado escrevendo no SGAccelerometer que o SGTilt le, e o
//toque, pela SGTouchScreen, como a superficie faria.

import XCTest
@testable import Game
@testable import SGames2D

final class SampleTests: XCTestCase
{
	private var tilt: SGTilt?

	private func makeEngine(_ cena: Cena) -> SGEngine
	{
		let engine = SGEngine(width: 1920, height: 1080, offscreen: true)
		registerScenes(engine)
		//O host registra a inclinacao e o mapa dela; aqui, o mesmo
		engine.inputMap.bindTilt()
		let fonte = SGTilt(accelerometer: engine.accelerometer)
		engine.inputSources.append(fonte)
		tilt = fonte
		engine.setCurrentLevel(cena.rawValue)
		awaitLoading(engine)
		engine.stepOnce()
		XCTAssertTrue(engine.scenes.currentKey == cena.key, "cena \(cena) nao entrou")
		return engine
	}

	//Inclina o aparelho: em paisagem, o eixo y do acelerometro e o x da tela
	//(com o sinal do SGTilt); z fica a gravidade
	private func inclina(_ engine: SGEngine, x: Double, y: Double = 0)
	{
		guard let tilt = tilt else { return }
		engine.accelerometer.update(y / tilt.signY, x / tilt.signX, 1)
	}

	// ---- menu -------------------------------------------------------------

	func testMenuListaAsQuatroModalidadesEUmToqueAbreAEscolhida()
	{
		let engine = makeEngine(.menu)
		guard let menu = engine.currentLevel as? CenaMenu else { return XCTFail("sem menu") }
		XCTAssertEqual(menu.itens.map { $0.texto }.prefix(4), ["Shooter Vertical", "Plataforma do Gato", "Mundo Isometrico", "Cidade Top-Down"])

		//Toca no segundo item (o gato)
		let item = menu.itens[1]
		engine.touchScreen.onTap(item.position.x, item.position.y + 20)
		engine.stepOnce()
		XCTAssertTrue(engine.scenes.hasPending)
		awaitLoading(engine)
		var passos = 0
		while !(engine.currentLevel is CenaGato) && passos < 60
		{
			engine.stepOnce()
			passos += 1
		}
		XCTAssertTrue(engine.currentLevel is CenaGato)
	}

	func testMenuFocaOItemSobODedoEDestaca()
	{
		let engine = makeEngine(.menu)
		guard let menu = engine.currentLevel as? CenaMenu else { return XCTFail("sem menu") }
		let item = menu.itens[2]
		XCTAssertFalse(item.focado)
		//Um dedo parado sobre o item (sem soltar) so foca; SOLTAR sobre ele ativa
		engine.touchScreen.onTouchDown(item.position.x, item.position.y + 20)
		engine.stepOnce()
		XCTAssertTrue(item.focado)
		XCTAssertFalse(engine.scenes.hasPending, "pousar o dedo nao abre a cena")
		engine.touchScreen.onTouchUp()
		engine.stepOnce()
		XCTAssertTrue(engine.scenes.hasPending, "soltar sobre o item abre a cena")
	}

	func testMenuNaoMoveOSeletorComAInclinacao()
	{
		let engine = makeEngine(.menu)
		guard let menu = engine.currentLevel as? CenaMenu else { return XCTFail("sem menu") }
		XCTAssertTrue(menu.itens[0].focado)
		//O aparelho pende para a frente e para tras por um bom tempo: o foco
		//fica onde estava e nenhuma cena e pedida
		inclina(engine, x: 0, y: 0.9)
		for _ in 0 ..< 40 { engine.stepOnce() }
		inclina(engine, x: 0, y: -0.9)
		for _ in 0 ..< 40 { engine.stepOnce() }
		XCTAssertTrue(menu.itens[0].focado, "a inclinacao nao move o seletor do menu")
		XCTAssertFalse(engine.scenes.hasPending)
		//O direcional continua movendo
		engine.input.setKey(.dpadDown, down: true)
		engine.stepOnce()
		XCTAssertTrue(menu.itens[1].focado)
	}

	func testMenuSoltarForaDoItemNaoAtiva()
	{
		let engine = makeEngine(.menu)
		guard let menu = engine.currentLevel as? CenaMenu else { return XCTFail("sem menu") }
		let item = menu.itens[1]
		engine.touchScreen.onTouchDown(item.position.x, item.position.y + 20)
		engine.stepOnce()
		//O dedo desliza para fora de todos os itens e solta
		engine.touchScreen.onTouchMoved(item.position.x, 1000)
		engine.touchScreen.onTouchUp()
		engine.stepOnce()
		XCTAssertFalse(engine.scenes.hasPending)
	}

	// ---- botao de voltar ---------------------------------------------------

	func testBotaoDeVoltarNoTopoVoltaAoMenuSemPular()
	{
		let engine = makeEngine(.gato)
		guard let gato = engine.currentLevel as? CenaGato else { return XCTFail("sem cena do gato") }
		let safe = engine.viewport.safeRect
		let botao = SGVector2D(Double(safe.midX), Double(safe.minY) + 40)

		//Pressionar e soltar sobre o botao: volta ao menu; o toque nao vira pulo
		engine.touchScreen.onTouchDown(botao.x, botao.y)
		engine.stepOnce()
		XCTAssertFalse(engine.scenes.hasPending)
		engine.touchScreen.onTouchUp()
		engine.stepOnce()
		XCTAssertTrue(engine.scenes.hasPending, "o botao de voltar pede o menu")
		XCTAssertTrue(gato.gameOver == false)
		awaitLoading(engine)
		var passos = 0
		while !(engine.currentLevel is CenaMenu) && passos < 60
		{
			engine.stepOnce()
			passos += 1
		}
		XCTAssertTrue(engine.currentLevel is CenaMenu)
	}

	func testBotaoDeVoltarPorTapNasOutrasModalidades()
	{
		for cena in [Cena.iso, .topdown, .game]
		{
			let engine = makeEngine(cena)
			let safe = engine.viewport.safeRect
			engine.touchScreen.onTap(Double(safe.midX), Double(safe.minY) + 40)
			engine.stepOnce()
			XCTAssertTrue(engine.scenes.hasPending, "\(cena): o tap no botao de voltar pede o menu")
		}
	}

	// ---- gato -------------------------------------------------------------

	func testGatoCaiNoChaoInclinarCorreETocarPula()
	{
		let engine = makeEngine(.gato)
		guard let cena = engine.currentLevel as? CenaGato else { return XCTFail("sem cena") }
		let gato = try? XCTUnwrap(cena.root.children.first { $0.behavior(SGPlatformerBody.self) != nil })
		guard let jogador = gato, let corpo = jogador.behavior(SGPlatformerBody.self) else { return XCTFail("sem gato") }

		//Cai ate o chao
		for _ in 0 ..< 30 { engine.stepOnce() }
		XCTAssertTrue(corpo.isGrounded, "o gato deveria estar no chao")
		let xInicial = jogador.position.x

		//Inclinar para a direita corre para a direita
		inclina(engine, x: 0.6)
		for _ in 0 ..< 15 { engine.stepOnce() }
		XCTAssertGreaterThan(jogador.position.x, xInicial + 50)
		inclina(engine, x: 0)
		for _ in 0 ..< 10 { engine.stepOnce() }

		//Tocar pula: o corpo sobe e sai do chao
		let yNoChao = jogador.position.y
		engine.touchScreen.onTouchDown(960, 540)
		engine.stepOnce()
		XCTAssertTrue(corpo.isRising)
		engine.stepOnce()
		XCTAssertLessThan(jogador.position.y, yNoChao - 10)
		XCTAssertFalse(corpo.isGrounded)

		//Soltar cedo encurta o pulo
		let subidaAntes = corpo.velocity.y
		engine.touchScreen.onTouchUp()
		engine.stepOnce()
		XCTAssertGreaterThan(corpo.velocity.y, subidaAntes)   //menos negativo
		XCTAssertEqual(cena.vidas, 3)
		XCTAssertFalse(cena.gameOver)
	}

	// ---- isometrico ---------------------------------------------------------

	func testIsoToqueNumaCelulaTracaCaminhoEAnda()
	{
		let engine = makeEngine(.iso)
		guard let cena = engine.currentLevel as? CenaIso else { return XCTFail("sem cena") }
		let origem = cena.celula
		XCTAssertTrue(cena.caminho.isEmpty)

		//Uma celula andavel a algumas colunas de distancia, tocada na tela
		var destino = SGCell(origem.column + 3, origem.row)
		while !cena.andavel(destino.column, destino.row) { destino = SGCell(destino.column + 1, destino.row) }
		let mundo = cena.centroDaCelula(destino)
		let tela = engine.camera.worldToDesign(mundo)
		engine.touchScreen.onTap(tela.x, tela.y)
		engine.stepOnce()
		XCTAssertFalse(cena.caminho.isEmpty, "o toque deveria tracar um caminho")
		XCTAssertEqual(cena.alvo, destino)

		//Anda ate chegar
		for _ in 0 ..< 120 where !cena.caminho.isEmpty { engine.stepOnce() }
		XCTAssertEqual(cena.celula, destino)
	}

	func testIsoInclinarAndaCelulaACelula()
	{
		let engine = makeEngine(.iso)
		guard let cena = engine.currentLevel as? CenaIso else { return XCTFail("sem cena") }
		let origem = cena.celula
		inclina(engine, x: 0.7)
		for _ in 0 ..< 40 { engine.stepOnce() }
		XCTAssertNotEqual(cena.celula, origem, "inclinar deveria mover o gato")
		XCTAssertTrue(cena.andavel(cena.celula.column, cena.celula.row))
	}

	// ---- top-down -----------------------------------------------------------

	func testTopDownSegurarODedoAceleraEInclinarVira()
	{
		let engine = makeEngine(.topdown)
		guard let cena = engine.currentLevel as? CenaTopDown else { return XCTFail("sem cena") }
		XCTAssertEqual(cena.velocidade, 0)
		let rumoInicial = cena.rumo

		engine.touchScreen.onTouchDown(960, 540)
		for _ in 0 ..< 10 { engine.stepOnce() }
		XCTAssertGreaterThan(cena.velocidade, 100)

		inclina(engine, x: 0.6)
		for _ in 0 ..< 10 { engine.stepOnce() }
		XCTAssertGreaterThan(cena.rumo, rumoInicial, "inclinar para a direita vira no sentido horario")

		//Sem dedo e sem inclinacao, o arrasto freia
		inclina(engine, x: 0)
		engine.touchScreen.onTouchUp()
		let antes = cena.velocidade
		for _ in 0 ..< 10 { engine.stepOnce() }
		XCTAssertLessThan(cena.velocidade, antes)
	}

	func testTopDownAguaBloqueiaOCarro()
	{
		let engine = makeEngine(.topdown)
		guard let cena = engine.currentLevel as? CenaTopDown else { return XCTFail("sem cena") }
		//O canto (0,0) do mapa Junior e agua
		XCTAssertTrue(cena.bloqueado(SGVector2D(10, 10)))
	}

	// ---- calibracao ---------------------------------------------------------

	func testDoisDedosCalibramAInclinacao()
	{
		let engine = makeEngine(.game)
		inclina(engine, x: 0.5)
		engine.stepOnce()
		XCTAssertNotEqual(engine.snapshot.axis(.tiltX), 0)
		engine.touchScreen.onTwoFingerTap()
		engine.stepOnce()   //a cena calibra no passo
		engine.stepOnce()   //a fonte escreve o valor novo no quadro seguinte
		XCTAssertEqual(engine.snapshot.axis(.tiltX), 0, accuracy: 1e-9)
	}
}

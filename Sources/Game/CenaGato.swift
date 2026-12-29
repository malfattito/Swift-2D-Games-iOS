//A plataforma horizontal do gato, portada da cat_platformer_scene.dart do
//example/ do motor Dart. O nivel vem do lay_level.bmp da pasta horizontal
//(um pixel por celula, 242x10), auto-tilado; cachorros e hidrantes nascem nos
//trechos andaveis, peixes sobre as plataformas altas e nos pocos; a agua no
//fundo mata. INCLINAR o aparelho corre; TOCAR a tela pula (soltar cedo
//encurta o pulo). O mundo e em pixels do tileset (64 por celula), com a
//camera enquadrando 12 linhas (10 do mapa + 2 de ceu).

import CoreGraphics
import Foundation
import SGames2D

final class CenaGato: SGLevel
{
	private static let tile = GatoAssets.tile
	private static let colunaInicial = 2
	private static let checkpointACada = 40
	private static let linhasDeCeu = 2

	private var chao: SGTileLayer?
	private var agua: SGTileLayer?
	private var ceu: SGTileLayer?
	private let botaoVoltar = BotaoVoltar()
	private var gato: Gato?
	private var cachorros: [Cachorro] = []
	private var hidrantes: [Hidrante] = []
	private var peixes: [Peixe] = []
	private var mapa = SGTileMap(columns: 1, rows: 1)
	private var mapaDaAgua = SGTileMap(columns: 1, rows: 1)
	private var quadroDaAgua = 0

	private(set) var vidas = 3
	private(set) var pontos = 0
	private var pontosPendentes = 0
	private var colunaCheckpoint = CenaGato.colunaInicial
	private var ultimoChaoSeguro: SGVector2D?
	private(set) var gameOver = false
	private(set) var nivelCompleto = false
	private var larguraDoMapa = 0.0
	private var alturaDoMapa = 0.0

	private var cabeca: SGImage?
	private var peixeHud: SGImage?
	private var somPeixe: SGSoundEffect?
	private var somPulo: SGSoundEffect?
	private var somDano: SGSoundEffect?
	private var somAgua: SGSoundEffect?

	//A folha do gato e as demais decodificam antes da troca, fora da thread
	//principal, enquanto o menu segue com a barra de carregamento
	override func preloadImages() -> [URL]
	{
		return GatoAssets.todas
	}

	override func preloadSounds() -> [URL]
	{
		return ["toc", "click", "hit", "boom"].map { Resources.sound($0, "wav") }
	}

	override func initScene()
	{
		setBackgroundColor(SGColor(argb: 0xFF7EC8F0))

		somPeixe = loadSound(Resources.sound("toc", "wav"))
		somPulo = loadSound(Resources.sound("click", "wav"))
		somDano = loadSound(Resources.sound("hit", "wav"))
		somAgua = loadSound(Resources.sound("boom", "wav"))

		cabeca = SGImageManager.loadImageOrPlaceholder(GatoAssets.cabeca, width: 64, height: 64)
		peixeHud = SGImageManager.loadImageOrPlaceholder(GatoAssets.peixe, width: 50, height: 25)

		//O MAPA DE CORES, AUTO-TILADO
		let carregado = SGImageManager.loadImage(GatoAssets.mapa).flatMap { SGColorIndexedMapLoader(GatoAssets.paleta).load($0) }
		let mapa = carregado ?? CenaGato.mapaDeEmergencia()
		autoTila(mapa)
		self.mapa = mapa
		larguraDoMapa = Double(mapa.columns) * CenaGato.tile
		alturaDoMapa = Double(mapa.rows) * CenaGato.tile

		montaFundo()

		//A CAMADA DO CHAO (colisao do corpo de plataforma)
		let solo = SGImageManager.loadImageOrPlaceholder(GatoAssets.chao, width: 256, height: 128)
		let camada = SGTileLayer(map: mapa, tileset: SGSpriteSheet(solo, rows: 2, columns: 4), wrap: false)
		camada.zIndex = 0
		root.add(camada)
		chao = camada

		let jogador = Gato(gameManager, chao: camada)
		root.add(jogador.sprite)
		jogador.corpo.onLanded = { [weak self] in self?.somPulo?.setVolume(15); self?.somPulo?.play() }
		gato = jogador

		populaDoMapa(mapa)
	}

	//Sem o bmp no bundle, um chao reto para a cena nao ficar vazia
	private static func mapaDeEmergencia() -> SGTileMap
	{
		let mapa = SGTileMap(columns: 60, rows: 10)
		mapa.fillRect(column: 0, row: 6, width: 60, height: 1, GatoAssets.gramaMeio)
		mapa.fillRect(column: 0, row: 7, width: 60, height: 3, GatoAssets.terra)
		return mapa
	}

	//O CEU: um tile de 512 repetido so na horizontal, com zoom para cobrir a
	//janela inteira (ceu + nivel), andando a um decimo da camera (parallax)
	private func montaFundo()
	{
		let alturaDaJanela = alturaDoMapa + Double(CenaGato.linhasDeCeu) * CenaGato.tile
		let imagem = SGImageManager.loadImageOrPlaceholder(GatoAssets.ceu, width: 512, height: 512)
		let camada = SGTileLayer(map: SGTileMap(columns: 1, rows: 1, fill: 0), tileset: SGSpriteSheet(imagem),
		                         wrap: false, wrapX: true, wrapY: false, zoom: alturaDaJanela / 512)
		camada.zIndex = -20
		camada.position = SGVector2D(0, -Double(CenaGato.linhasDeCeu) * CenaGato.tile)
		root.add(camada)
		ceu = camada
	}

	private func populaDoMapa(_ mapa: SGTileMap)
	{
		let placa = SGImageManager.loadImageOrPlaceholder(GatoAssets.placa, width: 64, height: 64)
		let trechos = trechosAndaveis(mapa)
		var indice = 0
		for trecho in trechos
		{
			let topo = Double(trecho.linha) * CenaGato.tile
			if trecho.comprimento >= 9 && trecho.inicio > CenaGato.colunaInicial + 6
			{
				let poeCachorro = indice % 2 == 0 || trecho.comprimento >= 24
				let poeHidrante = indice % 2 == 1 || trecho.comprimento >= 24
				if poeCachorro
				{
					let minX = Double(trecho.inicio + 1) * CenaGato.tile + 32
					let maxX = Double(trecho.fim - 1) * CenaGato.tile + 32
					let cachorro = Cachorro(gameManager, minX: minX, maxX: maxX, position: SGVector2D((minX + maxX) / 2, topo))
					cachorros.append(cachorro)
					root.add(cachorro.sprite)

					let aviso = SGSprite(image: placa)
					aviso.anchor = SGVector2D(0.5, 1)
					aviso.zIndex = 4
					aviso.position = SGVector2D(Double(trecho.inicio) * CenaGato.tile + 32, topo)
					root.add(aviso)
				}
				if poeHidrante
				{
					let coluna = trecho.inicio + trecho.comprimento * 2 / 3
					let hidrante = Hidrante(gameManager, position: SGVector2D(Double(coluna) * CenaGato.tile + 32, topo),
					                        fase: Double(indice % 3) * 0.9)
					hidrantes.append(hidrante)
					root.add(hidrante.sprite)
				}
				indice += 1
			}
			//Peixes sobre as plataformas flutuantes (acima da linha do chao)
			if trecho.linha < 6
			{
				var coluna = trecho.inicio
				while coluna <= trecho.fim
				{
					adicionaPeixe(SGVector2D(Double(coluna) * CenaGato.tile + 32, topo - 56))
					coluna += 2
				}
			}
		}

		//A AGUA ENCHE TODA CELULA VAZIA DA ULTIMA LINHA, TAMBEM SOB PLATAFORMAS
		//SUSPENSAS; E UMA CAMADA PROPRIA PARA O GATO TESTAR CAIXA x CAMADA
		let mapaDaAgua = SGTileMap(columns: mapa.columns, rows: mapa.rows)
		let fundo = mapa.rows - 1
		for coluna in 0 ..< mapa.columns where !mapa.isFilled(coluna, fundo)
		{
			mapaDaAgua.set(coluna, fundo, 0)
			let pocoAberto = !mapa.isFilled(coluna, 6) && !mapa.isFilled(coluna, 7) && !mapa.isFilled(coluna, 8)
			if coluna % 2 == 1 && pocoAberto
			{
				adicionaPeixe(SGVector2D(Double(coluna) * CenaGato.tile, 4 * CenaGato.tile))
			}
		}
		let imagemDaAgua = SGImageManager.loadImageOrPlaceholder(GatoAssets.agua, width: 256, height: 256)
		let camadaDaAgua = SGTileLayer(map: mapaDaAgua, tileset: SGSpriteSheet(imagemDaAgua, rows: 4, columns: 4), wrap: false)
		camadaDaAgua.zIndex = -1
		root.add(camadaDaAgua)
		agua = camadaDaAgua
		self.mapaDaAgua = mapaDaAgua

		//TRES LINHAS DO TILESET DA AGUA SAO OS QUADROS DA ONDA: CICLA
		scheduler.every(0.25) { [weak self] in self?.avancaOnda() }
	}

	private func avancaOnda()
	{
		quadroDaAgua = (quadroDaAgua + 1) % 3
		let quadro = quadroDaAgua * 4
		let fundo = mapaDaAgua.rows - 1
		for coluna in 0 ..< mapaDaAgua.columns where mapaDaAgua.isFilled(coluna, fundo)
		{
			mapaDaAgua.set(coluna, fundo, quadro)
		}
	}

	private func adicionaPeixe(_ posicao: SGVector2D, valor: Int = 40)
	{
		let peixe = Peixe(gameManager, position: posicao, valor: valor)
		peixes.append(peixe)
		root.add(peixe.sprite)
	}

	//A GRAMA GANHA O QUADRO CERTO PELOS VIZINHOS (ponta esquerda, meio, ponta
	//direita ou plataforma solta)
	private func autoTila(_ mapa: SGTileMap)
	{
		let grama: Set<Int> = [GatoAssets.gramaEsquerda, GatoAssets.gramaMeio, GatoAssets.gramaMeioAlt,
		                       GatoAssets.gramaDireita, GatoAssets.plataforma]
		for linha in 0 ..< mapa.rows
		{
			for coluna in 0 ..< mapa.columns where grama.contains(mapa.get(coluna, linha))
			{
				let esquerdaSolida = coluna > 0 && mapa.isFilled(coluna - 1, linha)
				let direitaSolida = coluna < mapa.columns - 1 && mapa.isFilled(coluna + 1, linha)
				let quadro: Int
				switch (esquerdaSolida, direitaSolida)
				{
				case (false, false): quadro = GatoAssets.plataforma
				case (false, true): quadro = GatoAssets.gramaEsquerda
				case (true, false): quadro = GatoAssets.gramaDireita
				case (true, true): quadro = coluna % 2 == 0 ? GatoAssets.gramaMeio : GatoAssets.gramaMeioAlt
				}
				mapa.set(coluna, linha, quadro)
			}
		}
	}

	private struct Trecho
	{
		let linha: Int
		let inicio: Int
		let fim: Int
		var comprimento: Int { return fim - inicio + 1 }
	}

	//Os trechos de celulas cheias com ar em cima (onde da para andar)
	private func trechosAndaveis(_ mapa: SGTileMap) -> [Trecho]
	{
		var trechos: [Trecho] = []
		for linha in 0 ..< mapa.rows
		{
			var inicio = -1
			for coluna in 0 ... mapa.columns
			{
				let andavel = coluna < mapa.columns && mapa.isFilled(coluna, linha)
					&& (linha == 0 || !mapa.isFilled(coluna, linha - 1))
				if andavel && inicio < 0
				{
					inicio = coluna
				}
				else if !andavel && inicio >= 0
				{
					trechos.append(Trecho(linha: linha, inicio: inicio, fim: coluna - 1))
					inicio = -1
				}
			}
		}
		return trechos
	}

	override func onEnter()
	{
		guard let camera = camera, let viewport = viewport else { return }
		let alturaDaJanela = alturaDoMapa + Double(CenaGato.linhasDeCeu) * CenaGato.tile
		camera.reset()
		camera.zoom = viewport.height / alturaDaJanela
		camera.bounds = CGRect(x: 0, y: -Double(CenaGato.linhasDeCeu) * CenaGato.tile, width: larguraDoMapa, height: alturaDaJanela)
		reinicia()
	}

	private func reinicia()
	{
		vidas = 3
		pontos = 0
		pontosPendentes = 0
		colunaCheckpoint = CenaGato.colunaInicial
		ultimoChaoSeguro = nil
		gameOver = false
		nivelCompleto = false
		for peixe in peixes { peixe.sprite.visible = true }
		renasce()
	}

	private func renasce()
	{
		gato?.renasce(em: SGVector2D(Double(colunaCheckpoint) * CenaGato.tile + 32, alturaDaSuperficie(colunaCheckpoint)))
		if let gato = gato
		{
			camera?.lookAt(SGVector2D(gato.position.x, cameraY))
			posicionaCeu()
		}
	}

	private func alturaDaSuperficie(_ coluna: Int) -> Double
	{
		for linha in 0 ..< mapa.rows where mapa.isFilled(coluna, linha)
		{
			return Double(linha) * CenaGato.tile
		}
		return 6 * CenaGato.tile
	}

	private var cameraY: Double { return (alturaDoMapa - Double(CenaGato.linhasDeCeu) * CenaGato.tile) / 2 }

	//O CEU ANDA A 10% DA CAMERA (parallax): a camada segue a camera em 90%
	private func posicionaCeu()
	{
		guard let camera = camera, let ceu = ceu else { return }
		ceu.position = SGVector2D(camera.position.x * 0.9, -Double(CenaGato.linhasDeCeu) * CenaGato.tile)
	}

	override func execute()
	{
		guard let gato = gato, let engine = gameManager else { return }
		let dt = SGTimeManager.getDeltaTime()
		trataCalibracao()

		//O BOTAO DE VOLTAR NO TOPO DA TELA; UM DEDO SOBRE ELE NAO PULA
		if botaoVoltar.trata(engine, input)
		{
			irParaCena(.menu)
			return
		}
		let ponteiro = input.pointer
		let toqueNoJogo = ponteiro.justPressed && !botaoVoltar.contains(ponteiro.position)
		let toque = toqueNoJogo || justPressed(.fire) || justPressed(.confirm)

		if gameOver || nivelCompleto
		{
			if toque { reinicia() }
			return
		}

		//INCLINAR (ou stick/direcional) CORRE; TOCAR PULA; SOLTAR ENCURTA O PULO
		gato.dirige(actions.horizontal(input))
		if toque, gato.pula()
		{
			somPulo?.setVolume(50)
			somPulo?.play()
			engine.haptics.play(.light)
		}
		if ponteiro.justReleased || actions.justReleased(.fire, input)
		{
			gato.cortaPulo()
		}

		gato.atualiza(dt)
		for cachorro in cachorros { cachorro.atualiza(dt) }
		for hidrante in hidrantes { hidrante.atualiza(dt) }
		for peixe in peixes where peixe.sprite.visible { peixe.atualiza(dt) }

		mantemNoNivel()
		lembraChaoSeguro()
		verificaCheckpoint()
		verificaPeixes()
		acertaPontos()
		verificaPerigos()

		camera?.follow(SGVector2D(gato.position.x, cameraY), smoothing: 0.12)
		posicionaCeu()

		if gato.position.x >= larguraDoMapa - 3 * CenaGato.tile
		{
			nivelCompleto = true
			gato.dirige(0)
			engine.haptics.play(.success)
		}
	}

	private func mantemNoNivel()
	{
		guard let gato = gato else { return }
		let x = min(max(gato.position.x, 20), larguraDoMapa - 20)
		if x != gato.position.x { gato.position.x = x }
	}

	private func lembraChaoSeguro()
	{
		guard let gato = gato, gato.corpo.isGrounded else { return }
		let coluna = Int((gato.position.x / CenaGato.tile).rounded(.down))
		let linha = Int((gato.position.y / CenaGato.tile).rounded(.down))
		if mapa.isFilled(coluna, linha) { ultimoChaoSeguro = gato.position }
	}

	private func verificaCheckpoint()
	{
		guard let gato = gato else { return }
		let coluna = Int((gato.position.x / CenaGato.tile).rounded(.down))
		if coluna >= colunaCheckpoint + CenaGato.checkpointACada && gato.corpo.isGrounded
			&& mapa.isFilled(coluna, Int((gato.position.y / CenaGato.tile).rounded(.down)))
		{
			colunaCheckpoint = coluna
		}
	}

	private func verificaPeixes()
	{
		guard let gato = gato else { return }
		let caixa = gato.corpo.worldBox
		for peixe in peixes where peixe.sprite.visible && peixe.caixa.overlaps(caixa)
		{
			peixe.sprite.visible = false
			pontosPendentes += peixe.valor
			somPeixe?.play()
			gameManager?.haptics.play(.selection)
		}
	}

	private func acertaPontos()
	{
		if pontosPendentes > 0
		{
			pontos += 1
			pontosPendentes -= 1
		}
	}

	private func verificaPerigos()
	{
		guard let gato = gato, let agua = agua else { return }
		let caixa = gato.corpo.worldBox

		//CAIU NUM POCO: CAIXA x CAMADA DA AGUA
		let naAgua = agua.overlapsBox(caixa.translated(SGVector2D(0, -16) - agua.position))
		if gato.position.y > alturaDoMapa + 40 || naAgua
		{
			somAgua?.play()
			perdeVida()
			return
		}
		if gato.ferido { return }

		for cachorro in cachorros where cachorro.caixa.overlaps(caixa)
		{
			fere(pelaDireita: cachorro.sprite.position.x > gato.position.x)
			return
		}
		for hidrante in hidrantes where hidrante.esguichando && hidrante.caixaDoJato.overlaps(caixa)
		{
			fere(pelaDireita: hidrante.sprite.position.x > gato.position.x)
			return
		}
	}

	private func fere(pelaDireita: Bool)
	{
		somDano?.play()
		gameManager?.haptics.play(.heavy)
		gato?.fere(pelaDireita: pelaDireita)
		vidas -= 1
		if vidas < 0 { morre() }
	}

	private func perdeVida()
	{
		gameManager?.haptics.play(.heavy)
		vidas -= 1
		if vidas < 0
		{
			morre()
			return
		}
		//VOLTA CAINDO DO CEU SOBRE O ULTIMO CHAO SEGURO
		guard let seguro = ultimoChaoSeguro else
		{
			renasce()
			return
		}
		gato?.renasce(em: SGVector2D(seguro.x, -Double(CenaGato.linhasDeCeu) * CenaGato.tile))
	}

	private func morre()
	{
		vidas = 0
		gameOver = true
	}

	//O HUD: VIDAS (cabecas) A ESQUERDA, PEIXE E PONTOS A DIREITA, FAIXAS DE
	//FIM DE JOGO E A DICA DE CONTROLE
	override func renderHud(_ renderer: SGRenderer)
	{
		super.renderHud(renderer)
		guard let viewport = viewport else { return }
		let safe = viewport.safeRect
		botaoVoltar.posiciona(viewport)
		botaoVoltar.render(renderer)

		if let cabeca = cabeca
		{
			for index in 0 ..< vidas
			{
				let posicao = SGVector2D(Double(safe.minX) + 32 + Double(index) * 60, Double(safe.minY) + 32)
				renderer.drawImage(cabeca, source: cabeca.frameRect(index: 0, lines: 1, columns: 1), position: posicao,
				                   anchor: .half, scale: SGVector2D(0.9, 0.9), rotation: 0, flipX: false, flipY: false, opacity: 1)
			}
		}

		let margemPontos = 48.0
		if let peixeHud = peixeHud
		{
			let posicao = SGVector2D(Double(safe.maxX) - margemPontos - 170, Double(safe.minY) + 26)
			renderer.drawImage(peixeHud, source: peixeHud.frameRect(index: 0, lines: 1, columns: 1), position: posicao,
			                   anchor: .half, scale: SGVector2D(1.4, 1.4), rotation: 0, flipX: false, flipY: false, opacity: 1)
		}
		renderer.drawText(String(format: "%05d", pontos), at: SGVector2D(Double(safe.maxX) - margemPontos, Double(safe.minY)),
		                  style: SGTextStyle.hud.with(color: SGColor(argb: 0xFF14263B), align: .right))
		renderer.drawText(dicaDeControle("toque para pular"), at: SGVector2D(viewport.center.x, Double(safe.maxY) - 36),
		                  style: SGTextStyle.caption.with(color: SGColor(argb: 0xFF14263B), align: .center))

		if gameOver
		{
			faixa(renderer, "GAME OVER", "Toque para tentar de novo", SGColor(argb: 0xFFFF5A5A))
		}
		else if nivelCompleto
		{
			faixa(renderer, "NIVEL COMPLETO!", "Pontos \(pontos)  -  Toque para jogar de novo", SGColor(argb: 0xFF2ECC71))
		}
	}

	private func faixa(_ renderer: SGRenderer, _ titulo: String, _ subtitulo: String, _ cor: SGColor)
	{
		guard let centro = viewport?.center else { return }
		renderer.drawRect(CGRect(x: centro.x - 550, y: centro.y - 130, width: 1100, height: 260),
		                  SGPaint.fill(SGColor(argb: 0xB0102030)))
		renderer.drawText(titulo, at: SGVector2D(centro.x, centro.y - 90), style: SGTextStyle.title.with(color: cor))
		renderer.drawText(subtitulo, at: SGVector2D(centro.x, centro.y + 10), style: SGTextStyle.menu.with(fontSize: 36))
	}

	override func onBack() -> Bool
	{
		irParaCena(.menu)
		return true
	}

	override func free()
	{
		super.free()
		cachorros.removeAll()
		hidrantes.removeAll()
		peixes.removeAll()
		gato = nil
		chao = nil
		agua = nil
		ceu = nil
	}
}

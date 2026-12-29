//A cidade top-down com perspectiva, estilo GTA 1, portada da
//top_down_scene.dart do example/ do motor Dart: a cidade "Junior" da MakeMeDev
//vem de uma imagem de chao e uma de alturas (96 px por celula, parede por
//telhado), o mar e infinito pelo wrap do mapa, e o carro tem aceleracao,
//freio e direcao. O carro e um ATOR da camada: um predio mais proximo da
//camera o encobre. INCLINAR para os lados vira o carro; SEGURAR O DEDO na
//tela acelera (sem o dedo, inclinar para a frente acelera e para tras freia
//e da re). Agua e quebra-mar bloqueiam.

import CoreGraphics
import Foundation
import SGames2D

final class CenaTopDown: SGLevel
{
	private static let tile = CidadeTiles.tamanho
	private static let linhasVisiveis = 12.0

	//O modelo de direcao, em unidades de mundo por segundo
	private static let velocidadeMaxima = 480.0
	private static let velocidadeDeRe = 220.0
	private static let aceleracao = 520.0
	private static let freio = 900.0
	private static let arrasto = 260.0
	private static let taxaDeGiro = 2.6   //radianos por segundo a toda

	private var cidade: SGTileLayer?
	private var chao = SGTileMap(columns: 1, rows: 1)
	private var carro: SGSprite?
	private let botaoVoltar = BotaoVoltar()
	private(set) var rumo = -Double.pi / 2
	private(set) var velocidade = 0.0
	private var partida = SGVector2D.zero

	override func preloadImages() -> [URL]
	{
		return CidadeTiles.todas
	}

	override func initScene()
	{
		setBackgroundColor(SGColor(argb: 0xFF1E6EC8))

		//O CHAO E OS ANDARES, DAS DUAS IMAGENS INDEXADAS POR COR
		let chao = SGImageManager.loadImage(CidadeTiles.chao)
			.flatMap { SGColorIndexedMapLoader(CidadeTiles.paletaDoChao).load($0) } ?? CenaTopDown.cidadeDeEmergencia()
		let alturas = SGImageManager.loadImage(CidadeTiles.alturas)
			.flatMap { SGColorIndexedMapLoader(CidadeTiles.paletaDeAlturas).load($0) }
			?? SGTileMap(columns: chao.columns, rows: chao.rows, fill: 0)
		self.chao = chao

		let folha = SGImageManager.loadImageOrPlaceholder(CidadeTiles.folha, width: 768, height: 480)
		let camada = SGTileLayer(map: chao, tileset: SGSpriteSheet(folha, rows: CidadeTiles.linhasDaFolha, columns: CidadeTiles.colunasDaFolha),
		                         projection: CidadeTiles.projecao(), wrap: true)
		//Os andares moram no mapa de elevacao da camada; a projecao os
		//transforma em predios
		camada.elevation = alturas
		root.add(camada)
		cidade = camada

		//O CARRO E UM ATOR DA CAMADA; A PERSPECTIVA DOS PREDIOS PARTE DELE
		let veiculo = SGSprite(gameManager, 1, 1)
		veiculo.setSpriteImage(CidadeTiles.carro)
		camada.actors = [veiculo]
		(camada.projection as? SGTopDownProjection)?.cameraTarget = veiculo
		carro = veiculo

		partida = encontraPartida()
	}

	//Sem as imagens no bundle, um quarteirao de grama com uma rua no meio
	private static func cidadeDeEmergencia() -> SGTileMap
	{
		let mapa = SGTileMap(columns: 16, rows: 16, fill: CidadeTiles.grama)
		mapa.fillRect(column: 7, row: 0, width: 2, height: 16, CidadeTiles.ruaV)
		return mapa
	}

	//A RUA MAIS PROXIMA DO CENTRO DO MAPA
	private func encontraPartida() -> SGVector2D
	{
		let centroC = Double(chao.columns) / 2
		let centroL = Double(chao.rows) / 2
		var melhor: SGCell?
		var melhorDistancia = Double.infinity
		for linha in 0 ..< chao.rows
		{
			for coluna in 0 ..< chao.columns where CidadeTiles.ruas.contains(chao.get(coluna, linha))
			{
				let dc = Double(coluna) - centroC
				let dl = Double(linha) - centroL
				let d = dc * dc + dl * dl
				if d < melhorDistancia
				{
					melhorDistancia = d
					melhor = SGCell(coluna, linha)
				}
			}
		}
		let celula = melhor ?? SGCell(chao.columns / 2, chao.rows / 2)
		return SGVector2D((Double(celula.column) + 0.5) * CenaTopDown.tile, (Double(celula.row) + 0.5) * CenaTopDown.tile)
	}

	override func onEnter()
	{
		guard let camera = camera, let viewport = viewport, let carro = carro else { return }
		camera.reset()
		camera.zoom = viewport.height / (CenaTopDown.linhasVisiveis * CenaTopDown.tile)
		camera.bounds = nil
		carro.position = partida
		carro.snapTransform()
		rumo = -Double.pi / 2
		velocidade = 0
		camera.lookAt(carro.position)
	}

	override func execute()
	{
		trataCalibracao()
		if let engine = gameManager, botaoVoltar.trata(engine, input)
		{
			irParaCena(.menu)
			return
		}
		dirige(SGTimeManager.getDeltaTime())
		if let carro = carro
		{
			//A MIRA VAI A FRENTE DO CARRO, SENAO ELE CORRE COLADO NA BORDA DE TRAS
			let velocidadeNoMundo = SGVector2D(cos(rumo), sin(rumo)) * velocidade
			let antecipacao = SGCamera.steadyLead(smoothing: 0.18, dt: SGTimeManager.getDeltaTime())
			camera?.follow(carro.position, smoothing: 0.18, velocity: velocidadeNoMundo, lead: antecipacao)
		}
	}

	private func dirige(_ dt: TimeInterval)
	{
		guard let carro = carro, let engine = gameManager else { return }

		//O DEDO NA TELA ACELERA; SEM ELE, INCLINAR PARA A FRENTE ACELERA E PARA
		//TRAS FREIA (depois da re). INCLINAR PARA OS LADOS VIRA
		//O DEDO SOBRE O BOTAO DE VOLTAR NAO ACELERA
		let dedo = (engine.touchScreen.isTouching() && !botaoVoltar.contains(engine.touchScreen.getPosition())) || isDown(.fire)
		let acelerador = dedo ? 1.0 : -actions.vertical(input)
		let direcao = actions.horizontal(input)

		if acelerador > 0
		{
			velocidade = min(velocidade + CenaTopDown.aceleracao * acelerador * dt, CenaTopDown.velocidadeMaxima)
		}
		else if acelerador < 0
		{
			velocidade = velocidade > 0
				? max(velocidade - CenaTopDown.freio * dt, 0)
				: max(velocidade - CenaTopDown.aceleracao * dt, -CenaTopDown.velocidadeDeRe)
		}
		else
		{
			let passo = CenaTopDown.arrasto * dt
			velocidade = abs(velocidade) <= passo ? 0 : velocidade - passo * (velocidade > 0 ? 1 : -1)
		}

		//A DIRECAO CRESCE COM A VELOCIDADE, COMO UM VOLANTE, E INVERTE NA RE
		if direcao != 0 && abs(velocidade) > 5
		{
			let fator = min(max(abs(velocidade) / CenaTopDown.velocidadeMaxima, 0.25), 1.0)
			rumo += direcao * CenaTopDown.taxaDeGiro * fator * dt * (velocidade > 0 ? 1 : -1)
		}
		carro.rotation = rumo + Double.pi / 2

		if velocidade == 0 { return }

		let passo = SGVector2D(cos(rumo), sin(rumo)) * (velocidade * dt)
		let proxima = carro.position + passo
		if livre(proxima)
		{
			carro.position = proxima
			return
		}

		//DESLIZA AO LONGO DO OBSTACULO, EIXO POR EIXO, E PERDE QUASE TODA A VELOCIDADE
		let tentaX = SGVector2D(proxima.x, carro.position.y)
		let tentaY = SGVector2D(carro.position.x, proxima.y)
		if livre(tentaX)
		{
			carro.position = tentaX
		}
		else if livre(tentaY)
		{
			carro.position = tentaY
		}
		else
		{
			engine.haptics.play(.medium)
		}
		velocidade *= 0.35
	}

	//OS CANTOS E O NARIZ DO CARRO, NENHUM SOBRE PREDIO, AGUA OU QUEBRA-MAR
	private func livre(_ centro: SGVector2D) -> Bool
	{
		let meioComprimento = 50.0
		let meiaLargura = 26.0
		let frente = SGVector2D(cos(rumo), sin(rumo))
		let lado = SGVector2D(-frente.y, frente.x)
		let cantos: [(Double, Double)] = [(1, 1), (1, -1), (-1, 1), (-1, -1), (1, 0)]
		for (u, v) in cantos
		{
			let ponto = centro + frente * (meioComprimento * u) + lado * (meiaLargura * v)
			if bloqueado(ponto) { return false }
		}
		return true
	}

	func bloqueado(_ mundo: SGVector2D) -> Bool
	{
		guard let cidade = cidade else { return false }
		let local = mundo - cidade.position
		if cidade.isBlockedAt(local) { return true }
		return CidadeTiles.bloqueiam.contains(cidade.frameAt(local))
	}

	override func renderHud(_ renderer: SGRenderer)
	{
		super.renderHud(renderer)
		guard let viewport = viewport else { return }
		let safe = viewport.safeRect
		botaoVoltar.posiciona(viewport)
		botaoVoltar.render(renderer)
		let kmh = Int((abs(velocidade) / CenaTopDown.velocidadeMaxima * 120).rounded())
		renderer.drawText("Cidade Junior  -  \(dicaDeControle("segure o dedo para acelerar"))",
		                  at: SGVector2D(Double(safe.minX), Double(safe.minY)), style: .caption)
		renderer.drawText("\(kmh) km/h", at: SGVector2D(Double(safe.maxX), Double(safe.minY)),
		                  style: SGTextStyle.hud.with(align: .right))
	}

	override func onBack() -> Bool
	{
		irParaCena(.menu)
		return true
	}

	override func free()
	{
		super.free()
		cidade = nil
		carro = nil
	}
}

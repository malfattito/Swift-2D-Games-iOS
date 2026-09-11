//O mundo isometrico, portado da isometric_scene.dart do example/ do motor
//Dart: uma cidade de cubos (cubes_basic.png, CC0) com ruas, quadras de predios
//de varios andares, parques e uma orla de areia sobre a agua, montada em
//codigo. O gato e um ATOR da camada (os blocos mais proximos o encobrem) e
//anda por A* (SGGridPathfinder). TOCAR numa celula manda o gato ate ela;
//INCLINAR o aparelho o faz andar direto na direcao inclinada, celula a
//celula, enquanto houver chao.

import CoreGraphics
import Foundation
import SGames2D

final class CenaIso: SGLevel
{
	private static var cubos: URL { return Resources.image("cubes_basic", folder: "isometric") }

	//Quadros de cubes_basic.png (5 colunas por 4 linhas)
	private static let grama = 0, neve = 1, areia = 2, concreto = 3
	private static let vermelho = 10, agua = 11, azulado = 12, roxo = 13

	private static let colunas = 34
	private static let linhas = 34
	private static let tamanhoDaQuadra = 6   //celulas entre ruas
	private static let velocidade = 2.6      //celulas por segundo

	private var camada: SGTileLayer?
	private var mapa = SGTileMap(columns: CenaIso.colunas, rows: CenaIso.linhas, fill: CenaIso.agua)
	private var elevacao = SGTileMap(columns: CenaIso.colunas, rows: CenaIso.linhas, fill: 0)
	private var personagem: Andarilho?
	private var marcador: MarcadorDeAlvo?
	private var buscador: SGGridPathfinder?
	private let botaoVoltar = BotaoVoltar()

	private(set) var celula = SGCell(0, 0)
	private(set) var caminho: [SGCell] = []
	private var progresso = 0.0
	private(set) var alvo = SGCell(0, 0)

	override func preloadImages() -> [URL]
	{
		return [CenaIso.cubos, GatoAssets.gato]
	}

	override func initScene()
	{
		setBackgroundColor(SGColor(argb: 0xFF1C4F86))

		mapa = SGTileMap(columns: CenaIso.colunas, rows: CenaIso.linhas, fill: CenaIso.agua)
		elevacao = SGTileMap(columns: CenaIso.colunas, rows: CenaIso.linhas, fill: 0)
		montaCidade()

		let imagem = SGImageManager.loadImageOrPlaceholder(CenaIso.cubos, width: 640, height: 512)
		let camada = SGTileLayer(map: mapa, tileset: SGSpriteSheet(imagem, rows: 4, columns: 5),
		                         projection: SGIsoProjection(), wrap: false)
		camada.elevation = elevacao
		camada.elevationFillFrame = CenaIso.concreto
		//Cubos no tamanho nativo: um zoom fracionario duplica uma coluna de
		//texels a cada tantos, o que aparece como listras nas paredes
		camada.zoom = 1.0
		root.add(camada)
		self.camada = camada

		buscador = SGGridPathfinder(columns: CenaIso.colunas, rows: CenaIso.linhas) { [weak self] c, r in
			self?.andavel(c, r) ?? false
		}

		//O MARCADOR DE ALVO E UM ATOR DA CAMADA, ANTES DO PERSONAGEM: FICA NO
		//CHAO NA ORDEM DE PROFUNDIDADE, SOB O GATO E ATRAS DOS PREDIOS MAIS
		//PROXIMOS, EM VEZ DE PINTADO SOBRE TUDO
		let marcador = MarcadorDeAlvo(camada)
		let gato = Andarilho(gameManager)
		gato.escala(camada.zoom * 1.1)
		camada.actors = [marcador, gato]
		self.marcador = marcador
		personagem = gato
	}

	private func montaCidade()
	{
		let margem = 2
		var aleatorio = GeradorDeterministico(semente: 7)
		for linha in margem ..< (CenaIso.linhas - margem)
		{
			for coluna in margem ..< (CenaIso.colunas - margem)
			{
				let rua = (coluna - margem) % CenaIso.tamanhoDaQuadra == 0 || (linha - margem) % CenaIso.tamanhoDaQuadra == 0
				let naOrla = coluna == margem || linha == margem
					|| coluna == CenaIso.colunas - margem - 1 || linha == CenaIso.linhas - margem - 1
				if naOrla
				{
					poe(coluna, linha, CenaIso.areia, 1)
				}
				else if rua
				{
					poe(coluna, linha, CenaIso.concreto, 1)
				}
				else
				{
					poe(coluna, linha, CenaIso.grama, 1)
				}
			}
		}

		//QUADRAS: TODA CELULA DA QUADRA MENOS A BORDA DE UMA CELULA E PREDIO
		var quadraL = margem
		while quadraL < CenaIso.linhas - margem - 1
		{
			var quadraC = margem
			while quadraC < CenaIso.colunas - margem - 1
			{
				let parque = (quadraC / CenaIso.tamanhoDaQuadra + quadraL / CenaIso.tamanhoDaQuadra) % 4 == 1
				if !parque
				{
					let telhado = [CenaIso.vermelho, CenaIso.azulado, CenaIso.roxo, CenaIso.neve][aleatorio.proximo(4)]
					let andares = 2 + aleatorio.proximo(4)
					for linha in (quadraL + 2) ..< (quadraL + CenaIso.tamanhoDaQuadra - 1)
					{
						for coluna in (quadraC + 2) ..< (quadraC + CenaIso.tamanhoDaQuadra - 1)
						{
							if linha < CenaIso.linhas - margem - 1 && coluna < CenaIso.colunas - margem - 1
								&& mapa.get(coluna, linha) == CenaIso.grama
							{
								poe(coluna, linha, telhado, andares)
							}
						}
					}
				}
				quadraC += CenaIso.tamanhoDaQuadra
			}
			quadraL += CenaIso.tamanhoDaQuadra
		}
	}

	private func poe(_ coluna: Int, _ linha: Int, _ quadro: Int, _ nivel: Int)
	{
		mapa.set(coluna, linha, quadro)
		elevacao.set(coluna, linha, nivel)
	}

	func andavel(_ coluna: Int, _ linha: Int) -> Bool
	{
		guard coluna >= 0, linha >= 0, coluna < CenaIso.colunas, linha < CenaIso.linhas else { return false }
		return mapa.get(coluna, linha) != CenaIso.agua && elevacao.get(coluna, linha) <= 1
	}

	override func onEnter()
	{
		guard let camera = camera, let personagem = personagem, let camada = camada else { return }
		camera.reset()
		var inicio = SGCell(CenaIso.colunas / 2, CenaIso.linhas / 2)
		while !andavel(inicio.column, inicio.row)
		{
			inicio = SGCell(inicio.column + 1, inicio.row)
		}
		celula = inicio
		alvo = inicio
		caminho = []
		progresso = 0
		personagem.position = centroDaCelula(inicio)
		personagem.snapTransform()
		personagem.cell = inicio
		personagem.toca("espera")
		camera.lookAt(personagem.position + camada.position)
	}

	//O centro do topo do cubo da celula, ja levantado pela elevacao
	func centroDaCelula(_ celula: SGCell) -> SGVector2D
	{
		guard let camada = camada else { return .zero }
		let canto = camada.cellToLocal(celula.column, celula.row)
		let subida = Double(elevacao.get(celula.column, celula.row)) * camada.blockRise
		return canto + SGVector2D(camada.tileScreenWidth / 2, camada.blockRise / 2 - subida)
	}

	override func execute()
	{
		guard let camada = camada, let personagem = personagem else { return }
		let dt = SGTimeManager.getDeltaTime()
		trataCalibracao()
		if let engine = gameManager, botaoVoltar.trata(engine, input)
		{
			irParaCena(.menu)
			return
		}
		trataAlvo()
		marcador?.cell = alvo
		marcador?.andavel = andavel(alvo.column, alvo.row)
		marcador?.nivel = elevacao.get(alvo.column, alvo.row)
		anda(dt)
		camera?.follow(personagem.position + camada.position, smoothing: 0.08)
	}

	private func trataAlvo()
	{
		guard let engine = gameManager, let camada = camada, let camera = camera else { return }

		//UM TOQUE MANDA O PERSONAGEM ATE A CELULA TOCADA (fora do botao de voltar)
		if engine.touchScreen.tapped(), !botaoVoltar.contains(engine.touchScreen.getTapPosition())
		{
			let mundo = camera.designToWorld(engine.touchScreen.getTapPosition())
			if let escolhida = camada.pickCell(mundo - camada.position)
			{
				alvo = escolhida
				vaiPara(escolhida)
			}
		}

		//A INCLINACAO (ou direcional) ANDA DIRETO: A CADA CELULA CONCLUIDA, A
		//VIZINHA NA DIRECAO INCLINADA VIRA O PROXIMO PASSO, SE HOUVER CHAO
		if caminho.isEmpty, let direcao = direcaoInclinada()
		{
			let vizinha = SGCell(celula.column + direcao.column, celula.row + direcao.row)
			if andavel(vizinha.column, vizinha.row)
			{
				alvo = vizinha
				caminho = [vizinha]
				progresso = 0
			}
		}
		if justPressed(.confirm)
		{
			vaiPara(alvo)
		}
	}

	//Horizontal da tela = diagonal coluna+/linha-; vertical = coluna+/linha+
	private func direcaoInclinada() -> SGCell?
	{
		let h = actions.horizontal(input)
		let v = actions.vertical(input)
		var dc = 0
		var dr = 0
		if h > 0.5 { dc += 1; dr -= 1 } else if h < -0.5 { dc -= 1; dr += 1 }
		if v > 0.5 { dc += 1; dr += 1 } else if v < -0.5 { dc -= 1; dr -= 1 }
		if dc == 0 && dr == 0 { return nil }
		return SGCell(dc.signum(), dr.signum())
	}

	func vaiPara(_ destino: SGCell)
	{
		guard let buscador = buscador, andavel(destino.column, destino.row) else { return }
		if caminho.isEmpty
		{
			caminho = buscador.find(from: celula, to: destino)
			progresso = 0
			return
		}
		//TERMINA O PASSO EM CURSO, DEPOIS SEGUE PELA ROTA NOVA
		let proxima = caminho[0]
		caminho = [proxima] + buscador.find(from: proxima, to: destino)
	}

	private func anda(_ dt: TimeInterval)
	{
		guard let personagem = personagem else { return }
		if caminho.isEmpty
		{
			personagem.toca("espera")
			return
		}
		let proxima = caminho[0]
		let de = centroDaCelula(celula)
		let para = centroDaCelula(proxima)
		personagem.toca("anda")
		personagem.sprite.setMirror(para.x < de.x)
		progresso += CenaIso.velocidade * dt
		if progresso >= 1
		{
			progresso -= 1
			celula = proxima
			caminho.removeFirst()
			personagem.position = para
			personagem.cell = proxima
			return
		}
		personagem.position = de.lerp(para, progresso)
		//A ORDEM DE PROFUNDIDADE SEGUE A MAIS PROXIMA DAS DUAS CELULAS DO PASSO
		personagem.cell = progresso < 0.5 ? celula : proxima
	}

	override func renderHud(_ renderer: SGRenderer)
	{
		super.renderHud(renderer)
		guard let viewport = viewport else { return }
		let safe = viewport.safeRect
		let visivel = viewport.visibleRect
		renderer.drawRect(CGRect(x: visivel.minX, y: visivel.minY, width: visivel.width, height: safe.minY - visivel.minY + 40),
		                  SGPaint.fill(SGColor(argb: 0x88102030)))
		botaoVoltar.posiciona(viewport)
		botaoVoltar.render(renderer)
		renderer.drawText("Cidade isometrica  -  \(dicaDeControle("toque numa celula para ir ate ela"))",
		                  at: SGVector2D(Double(safe.minX), Double(safe.minY)), style: .caption)
		let estado = caminho.isEmpty ? "parado" : "\(caminho.count) passos"
		renderer.drawText("celula \(celula.column), \(celula.row)  -  \(estado)",
		                  at: SGVector2D(Double(safe.maxX), Double(safe.minY)), style: SGTextStyle.caption.with(align: .right))
	}

	override func onBack() -> Bool
	{
		irParaCena(.menu)
		return true
	}

	override func free()
	{
		super.free()
		camada = nil
		personagem = nil
		marcador = nil
		buscador = nil
	}
}

//O personagem: um no ocupante de celula (decide a profundidade na camada)
//com o sprite do gato como filho, ancorado nos pes
final class Andarilho: SGNode, SGCellOccupant
{
	var cell = SGCell(0, 0)
	let sprite: SGSprite

	init(_ engine: SGEngine?)
	{
		sprite = SGSprite(engine, 8, 8)
		sprite.setSpriteImage(GatoAssets.gato)
		sprite.anchor = SGVector2D(0.5, 1)
		Gato.adiciona(sprite, "espera", Array(16 ... 27), fps: 5, loop: true)
		Gato.adiciona(sprite, "anda", Array(29 ... 39), fps: 16, loop: true)
		super.init(name: "andarilho")
		add(sprite)
	}

	func escala(_ fator: Double) { scale = SGVector2D(fator, fator) }
	func toca(_ nome: String) { sprite.animation.play(nome) }
}

//O losango do alvo, desenhado no chao da celula (amarelo onde da para ir,
//vermelho onde nao da)
final class MarcadorDeAlvo: SGNode, SGCellOccupant
{
	let camada: SGTileLayer
	var cell = SGCell(0, 0)
	var andavel = true
	var nivel = 0

	init(_ camada: SGTileLayer)
	{
		self.camada = camada
		super.init(name: "alvo")
	}

	override func onRender(_ renderer: SGRenderer)
	{
		let canto = camada.cellToLocal(cell.column, cell.row) - SGVector2D(0, Double(nivel) * camada.blockRise)
		let w = camada.tileScreenWidth
		let h = camada.blockRise
		renderer.drawPolygon([canto + SGVector2D(w / 2, 0), canto + SGVector2D(w, h / 2),
		                      canto + SGVector2D(w / 2, h), canto + SGVector2D(0, h / 2)],
		                     SGPaint.stroke(andavel ? SGColor(argb: 0xFFFFD447) : SGColor(argb: 0xFFFF5A5A), width: 4))
	}
}

//Um gerador pseudoaleatorio com semente (LCG), para a cidade nascer igual
//em todo aparelho e em todo teste
struct GeradorDeterministico
{
	private var estado: UInt64

	init(semente: UInt64) { estado = semente &* 6364136223846793005 &+ 1442695040888963407 }

	mutating func proximo(_ limite: Int) -> Int
	{
		estado = estado &* 6364136223846793005 &+ 1442695040888963407
		return Int((estado >> 33) % UInt64(limite))
	}
}

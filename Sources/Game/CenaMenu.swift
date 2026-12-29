//O menu da amostra, como a MenuScene do example/ do motor Dart: o titulo, a
//lista de modalidades em texto e a mira que segue o dedo. O dedo sobre um
//item o foca; um toque (ou "confirmar" no controle) o ativa. Coordenadas de
//DESIGN (1920x1080).

import Foundation
import SGames2D

final class CenaMenu: SGLevel
{
	//AS ENTRADAS DO MENU: ROTULO E CENA (nil = sair)
	private static let entradas: [(String, Cena?)] = [
		("Shooter Vertical", .game),
		("Plataforma do Gato", .gato),
		("Mundo Isometrico", .iso),
		("Cidade Top-Down", .topdown),
		("Controles", .controles),
		("Creditos", .creditos),
		("Sair", nil)
	]

	private var mira: SGSprite?
	private var dica: SGTextNode?
	private(set) var itens: [ItemDeMenu] = []
	private var toc: SGSoundEffect?
	private var click: SGSoundEffect?
	private var ativado = false

	//NAVEGACAO POR DIRECIONAL/STICK E CONFIRMAR (controle fisico, teclado):
	//o toque continua valendo; o item focado e o destacado
	private let foco = SGFocusGroup()

	//O MAPA DO MENU NAO TEM A INCLINACAO: o mapa do motor liga o acelerometro
	//a moveUp/moveDown (bindTilt, para os jogos), e isso faria o seletor
	//passear sozinho conforme o aparelho pende. Direcional, stick, teclado e
	//botoes continuam valendo pelo mapa padrao
	private let mapaDoMenu = SGInputMap.standard()

	//LAYOUT: TITULO NO TOPO; ITENS EM LINHAS DE 84 A PARTIR DE y=330
	private let tituloY = 120.0
	private let primeiroItemY = 330.0
	private let passoItens = 84.0

	override func preloadImages() -> [URL]
	{
		return [Resources.image("mira")]
	}

	override func preloadSounds() -> [URL]
	{
		return ["click", "toc"].map { Resources.sound($0, "wav") }
	}

	override func initScene()
	{
		//FUNDO VERDE ESCURO
		setBackgroundColor(SGColor(argb: 0xFF10261D))

		//CARREGA OS EFEITOS DE SOM PELO NIVEL (referencias soltas em free)
		click = loadSound(Resources.sound("click", "wav"))
		toc = loadSound(Resources.sound("toc", "wav"))
		ativado = false

		guard let viewport = viewport else { return }
		let centroX = viewport.center.x

		//TITULO
		let titulo = SGTextNode("Swift Games Sample",
		                        style: SGTextStyle.title.with(fontSize: 96, color: SGColor(argb: 0xFF5FB3CE)))
		titulo.position = SGVector2D(centroX, tituloY)
		root.add(titulo)

		//OS ITENS
		itens = []
		for (index, entrada) in CenaMenu.entradas.enumerated()
		{
			let item = ItemDeMenu(entrada.0)
			item.position = SGVector2D(centroX, primeiroItemY + passoItens * Double(index))
			root.add(item)
			itens.append(item)
		}

		//A DICA DE CONTROLES NO RODAPE DA ZONA SEGURA
		let rodape = SGTextNode("", style: SGTextStyle.caption.with(color: SGColor(argb: 0xFF9BB5A8), align: .center))
		rodape.position = SGVector2D(centroX, Double(viewport.safeRect.maxY) - 40)
		root.add(rodape)
		dica = rodape

		//SPRITE DA MIRA, POR CIMA DE TUDO; SO APARECE COM O DEDO NA TELA
		let cursor = SGSprite(gameManager, 1, 1)
		cursor.setSpriteImage(Resources.image("mira"))
		cursor.zIndex = 10
		cursor.visible = false
		root.add(cursor)
		mira = cursor

		//O GRUPO DE FOCO SOBRE OS ITENS
		foco.setItems(itens)
		foco.onFocusChange = { [weak self] _ in self?.toc?.play() }
		foco.onActivate = { [weak self] index in self?.seleciona(index) }
		foco.focus(0)
		destacaFocado()
	}

	override func onEnter()
	{
		let caps = gameManager?.input.capabilities ?? SGInputCapabilities()
		dica?.text = caps.prefersFocusNavigation
			? "Direcional escolhe, A confirma, B volta"
			: "Toque num item para jogar  -  nos jogos: incline o aparelho e toque na tela"
	}

	private func seleciona(_ index: Int)
	{
		//UM TOQUE GERA O DEDO (ponteiro) E O TAP: SO A PRIMEIRA ATIVACAO VALE
		guard !ativado, index >= 0, index < CenaMenu.entradas.count else { return }
		ativado = true
		click?.play()
		gameManager?.haptics.play(.selection)

		guard let cena = CenaMenu.entradas[index].1 else
		{
			gameManager?.quit()
			return
		}
		irParaCena(cena, transition: .fade(duration: 0.6))
	}

	private func destacaFocado()
	{
		for index in 0 ..< itens.count
		{
			itens[index].setFocado(index == foco.focusedIndex)
		}
	}

	//O MENU E A RAIZ: ENGOLE O "voltar"
	override func onBack() -> Bool { return true }

	override func execute()
	{
		guard let touch = gameManager?.touchScreen else { return }

		//A MIRA SEGUE O DEDO ENQUANTO ELE ESTA NA TELA
		mira?.visible = touch.isTouching()
		mira?.position = touch.getPosition()

		//DIRECIONAL/STICK MOVEM O FOCO, "confirmar" ATIVA; O DEDO QUE PASSA
		//SOBRE UM ITEM TAMBEM O FOCA (e o pressionar sobre ele ativa)
		foco.update(mapaDoMenu, input, SGTimeManager.getDeltaTime())

		//UM TOQUE CURTO SELECIONA O ITEM SOB ELE
		if touch.tapped(), let index = itens.firstIndex(where: { $0.contains(touch.getTapPosition()) })
		{
			seleciona(index)
		}

		destacaFocado()
	}
}

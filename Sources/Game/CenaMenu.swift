//Porte da CenaMenu do repo Java: o titulo, os quatro botoes e a mira que segue
//o dedo. O dedo sobre um botao troca sua animacao e toca um som; o toque leva
//a cena correspondente. Coordenadas de DESIGN (1920x1080).

import SGames2D

final class CenaMenu: SGLevel
{
	private var mira: SGSprite?
	private var title: SGSprite?
	private let names = ["btn_play", "btn_controls", "btn_credits", "btn_exit"]
	private var vetButtons: [SGSprite] = []
	private var toc: SGSoundEffect?
	private var click: SGSoundEffect?

	//LAYOUT: TITULO (761x193) A 1.4x NO TOPO; BOTOES (615x135) A 0.9x EM
	//QUATRO LINHAS DE 160 A PARTIR DE y=400
	private let tituloY = 150.0
	private let zoomTitulo = 1.4
	private let primeiroBotaoY = 400.0
	private let passoBotoes = 160.0
	private let zoomBotao = 0.9

	override func initScene()
	{
		//FUNDO VERDE
		setBackgroundColor(SGColor(red: 0, green: 1, blue: 0))

		//CARREGA OS EFEITOS DE SOM
		click = SGSoundManager.loadSoundEffect(Resources.sound("click", "wav"))
		toc = SGSoundManager.loadSoundEffect(Resources.sound("toc", "wav"))

		guard let viewport = viewport else { return }
		let centroX = viewport.center.x

		//SPRITE DE TITULO
		let titulo = createSprite(Resources.image("gametitle"), 1, 1)
		titulo.zoom.setXY(zoomTitulo, zoomTitulo)
		titulo.position.setXY(centroX, tituloY)
		title = titulo

		//BOTOES: DUAS ANIMACOES DE UM QUADRO (NORMAL E DESTACADO)
		vetButtons = []
		for index in 0 ..< names.count
		{
			let botao = createSprite(Resources.image(names[index]), 2, 1)
			botao.addAnimation(1, true, 0)
			botao.addAnimation(1, true, 1)
			botao.zoom.setXY(zoomBotao, zoomBotao)
			botao.position.setXY(centroX, primeiroBotaoY + passoBotoes * Double(index))
			vetButtons.append(botao)
		}

		//SPRITE DA MIRA
		mira = createSprite(Resources.image("mira"), 1, 1)
	}

	override func execute()
	{
		guard let mira = mira, let touch = gameManager?.touchScreen else { return }

		//A MIRA SEGUE O DEDO (a posicao persiste o ultimo ponto tocado)
		mira.position = touch.getPosition()

		//UM TOQUE CURTO SELECIONA O BOTAO SOB ELE
		let tocou = touch.tapped()
		let pontoToque = touch.getTapPosition()

		//TESTA EVENTOS COM OS BOTOES
		for index in 0 ..< vetButtons.count
		{
			let botao = vetButtons[index]

			//DESTACA O BOTAO SOB A MIRA
			if botao.collide(mira)
			{
				if botao.getCurrentAnimationIndex() != 1
				{
					botao.setCurrentAnimation(1)
					toc?.play()
				}
			}
			else
			{
				botao.setCurrentAnimation(0)
			}

			//SELECIONA NO TOQUE, PELA POSICAO DO TOQUE
			if tocou && botao.contains(pontoToque)
			{
				click?.play()

				switch index
				{
				case 0: irParaCena(.game); return
				case 1: irParaCena(.controles); return
				case 2: irParaCena(.creditos); return
				default: gameManager?.quit(); return
				}
			}
		}
	}
}

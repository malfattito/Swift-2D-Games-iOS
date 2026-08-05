//Porte da CenaMenu do repo Java: o titulo, os quatro botoes e a mira que segue
//o mouse. Passar o ponteiro sobre um botao troca sua animacao e toca um som;
//clicar leva a cena correspondente.

import CoreGraphics
import SGames2D

final class CenaMenu: SGLevel
{
	private var mira: SGSprite?
	private var title: SGSprite?
	private let names = ["btn_play", "btn_controls", "btn_credits", "btn_exit"]
	private var vetButtons: [SGSprite] = []
	private var toc: SGSoundEffect?
	private var click: SGSoundEffect?

	override func initScene()
	{
		//FUNDO VERDE
		gameManager?.windowManager?.setBackgroundColor(CGColor(red: 0, green: 1, blue: 0, alpha: 1))

		//CARREGA OS EFEITOS DE SOM
		click = SGSoundManager.loadSoundEffect(Resources.sound("click", "wav"))
		toc = SGSoundManager.loadSoundEffect(Resources.sound("toc", "wav"))

		//A AREA DE DESENHO E A TELA DO APARELHO: TUDO E POSICIONADO EM PROPORCAO
		//DELA, NUNCA EM COORDENADAS FIXAS
		guard let window = gameManager?.windowManager else { return }
		let largura = Double(window.getResolutionWidth())
		let altura = Double(window.getResolutionHeight())
		let centroX = largura / 2

		//SPRITE DE TITULO: OCUPA ~55% DA LARGURA, SEM PASSAR DE 20% DA ALTURA
		let titulo = createSprite(Resources.image("gametitle"), 1, 1)
		let zoomTitulo = min(largura * 0.55 / Double(titulo.frameWidth),
		                     altura * 0.20 / Double(titulo.frameHeight))
		titulo.zoom.setXY(zoomTitulo, zoomTitulo)
		titulo.position.setXY(centroX, altura * 0.13)
		title = titulo

		//BOTOES: DUAS ANIMACOES DE UM QUADRO (NORMAL E DESTACADO). OS QUATRO
		//DIVIDEM A FAIXA VERTICAL ABAIXO DO TITULO; O ZOOM E O QUE COUBER TANTO
		//NA LARGURA QUANTO NA FAIXA DE CADA UM
		let topoBotoes = altura * 0.26
		let faixa = altura * 0.70 / Double(names.count)

		vetButtons = []
		for index in 0 ..< names.count
		{
			let botao = createSprite(Resources.image(names[index]), 2, 1)
			botao.addAnimation(1, true, 0)
			botao.addAnimation(1, true, 1)

			let zoom = min(largura * 0.34 / Double(botao.frameWidth),
			               faixa * 0.85 / Double(botao.frameHeight))
			botao.zoom.setXY(zoom, zoom)
			botao.position.setXY(centroX, topoBotoes + faixa * (Double(index) + 0.5))
			vetButtons.append(botao)
		}

		//SPRITE DA MIRA
		mira = createSprite(Resources.image("mira"), 1, 1)
	}

	override func execute()
	{
		guard let mira = mira, let touch = gameManager?.touchScreen else { return }

		//A MIRA SEGUE O DEDO NA TELA (a posicao persiste o ultimo ponto tocado)
		let ponto = touch.getPosition()
		mira.position.setX(ponto.getX())
		mira.position.setY(ponto.getY())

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
			if tocou && contem(botao, pontoToque)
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

	//O ponto cai dentro da caixa do botao? (centro em position, meia-extensao pelo
	//tamanho do quadro vezes o zoom)
	private func contem(_ botao: SGSprite, _ ponto: SGVector2D) -> Bool
	{
		let halfW = abs(Double(botao.frameWidth) * botao.zoom.getX()) / 2.0
		let halfH = abs(Double(botao.frameHeight) * botao.zoom.getY()) / 2.0
		return abs(ponto.getX() - botao.position.getX()) < halfW &&
		       abs(ponto.getY() - botao.position.getY()) < halfH
	}
}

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

		//CENTRO DA AREA DE DESENHO
		guard let window = gameManager?.windowManager else { return }
		let centroX = Double(window.getResolutionWidth()) / 2

		//SPRITE DE TITULO
		let titulo = createSprite(Resources.image("gametitle"), 1, 1)
		titulo.zoom.setXY(0.5, 0.5)
		titulo.position.setXY(centroX, 96)
		title = titulo

		//BOTOES: DUAS ANIMACOES DE UM QUADRO (NORMAL E DESTACADO)
		vetButtons = []
		for index in 0 ..< names.count
		{
			let botao = createSprite(Resources.image(names[index]), 2, 1)
			botao.addAnimation(1, true, 0)
			botao.addAnimation(1, true, 1)
			botao.zoom.setXY(0.6, 0.6)
			botao.position.setXY(centroX, 180 + 120 * Double(index))
			vetButtons.append(botao)
		}

		//SPRITE DA MIRA
		mira = createSprite(Resources.image("mira"), 1, 1)
	}

	override func execute()
	{
		guard let mira = mira, let input = gameManager?.inputManager else { return }

		//ATUALIZA A POSICAO DA MIRA COM O MOUSE
		let mouse = input.getMousePosition()
		mira.position.setX(mouse.getX())
		mira.position.setY(mouse.getY())

		//TESTA EVENTOS COM OS BOTOES
		for index in 0 ..< vetButtons.count
		{
			let botao = vetButtons[index]

			if botao.collide(mira)
			{
				if botao.getCurrentAnimationIndex() != 1
				{
					botao.setCurrentAnimation(1)
					toc?.play()
				}

				if input.mouseClicked()
				{
					switch index
					{
					case 0:
						click?.play()
						irParaCena(.game)
						return
					case 1:
						click?.play()
						irParaCena(.controles)
						return
					case 2:
						click?.play()
						irParaCena(.creditos)
						return
					default:
						click?.play()
						gameManager?.finish()
					}
				}
			}
			else
			{
				botao.setCurrentAnimation(0)
			}
		}
	}
}

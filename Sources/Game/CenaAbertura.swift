//Porte da CenaAbertura do repo Java: a splash screen. O logo entra grande e
//encolhe ate 0.5, espera, e passa para o menu.

import CoreGraphics
import SGames2D

final class CenaAbertura: SGLevel
{
	private var sprite: SGSprite?
	private var state = 0
	private var timer = SGTimer(1500)

	override func initScene()
	{
		//TIMER PARA MEDIR O TEMPO DA ABERTURA
		timer = SGTimer(1500)
		state = 0

		//FUNDO AMARELO
		gameManager?.windowManager?.setBackgroundColor(CGColor(red: 1, green: 1, blue: 0, alpha: 1))

		//CRIA O SPRITE NO CENTRO DA TELA COM ZOOM DE 6X
		guard let window = gameManager?.windowManager else { return }
		let logo = createSprite(Resources.image("spr_produtors"), 1, 1)
		logo.position.setX(Double(window.width) / 2)
		logo.position.setY(Double(window.height) / 2)
		logo.zoom.setXY(6, 6)
		sprite = logo
	}

	override func execute()
	{
		guard let sprite = sprite else { return }

		//PRIMEIRO ESTADO: DIMINUI O ZOOM ATE 0.5, DEPOIS ESPERA
		if state == 0
		{
			timer.update()

			if !timer.isTimeEnded()
			{
				return
			}

			sprite.zoom.setX(sprite.zoom.getX() - 0.25)
			sprite.zoom.setY(sprite.zoom.getY() - 0.25)

			if sprite.zoom.getX() <= 0.5
			{
				sprite.zoom.setXY(0.5, 0.5)
				timer.restart(2000)
				state = 1
			}
		}
		//SEGUNDO ESTADO: QUANDO O TEMPO ACABA, TROCA PARA O MENU
		else if state == 1
		{
			timer.update()

			if timer.isTimeEnded()
			{
				irParaCena(.menu)
				return
			}
		}
	}
}

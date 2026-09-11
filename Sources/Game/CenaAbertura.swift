//Porte da CenaAbertura do repo Java: a splash screen. O logo entra grande e
//encolhe ate o tamanho de repouso, espera, e passa para o menu. Tudo em
//unidades de DESIGN (1920x1080): o viewport leva a qualquer tela.

import SGames2D

final class CenaAbertura: SGLevel
{
	private var sprite: SGSprite?
	private var state = 0
	private var timer = SGTimer(1500)

	//ZOOM DE REPOUSO DO LOGO (1473 px -> ~1180 px de largura) E O QUANTO ELE
	//ENCOLHE POR PASSO: 22 PASSOS DE 6x ATE O REPOUSO, COMO NO PORTE ORIGINAL
	private let zoomAlvo = 0.8
	private var passoZoom: Double { return zoomAlvo * 5 / 22 }

	override func initScene()
	{
		//TIMER PARA MEDIR O TEMPO DA ABERTURA
		timer = SGTimer(1500)
		state = 0

		//FUNDO AMARELO
		setBackgroundColor(.yellow)

		guard let viewport = viewport else { return }

		//CRIA O SPRITE NO CENTRO DO DESIGN, 6X MAIOR QUE O REPOUSO
		let logo = createSprite(Resources.image("spr_produtors"), 1, 1)
		logo.position = viewport.center
		logo.zoom.setXY(zoomAlvo * 6, zoomAlvo * 6)
		sprite = logo
	}

	override func execute()
	{
		guard let sprite = sprite else { return }

		//PRIMEIRO ESTADO: DIMINUI O ZOOM ATE O ALVO, DEPOIS ESPERA
		if state == 0
		{
			timer.update()

			if !timer.isTimeEnded()
			{
				return
			}

			sprite.zoom.setX(sprite.zoom.getX() - passoZoom)
			sprite.zoom.setY(sprite.zoom.getY() - passoZoom)

			if sprite.zoom.getX() <= zoomAlvo
			{
				sprite.zoom.setXY(zoomAlvo, zoomAlvo)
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

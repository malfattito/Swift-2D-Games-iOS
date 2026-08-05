//Porte da CenaAbertura do repo Java: a splash screen. O logo entra grande e
//encolhe ate 0.5, espera, e passa para o menu.

import CoreGraphics
import SGames2D

final class CenaAbertura: SGLevel
{
	private var sprite: SGSprite?
	private var state = 0
	private var timer = SGTimer(1500)
	//ZOOM FINAL DO LOGO (proporcional a tela) E O QUANTO ELE ENCOLHE POR QUADRO
	private var zoomAlvo = 0.5
	private var passoZoom = 0.25

	override func initScene()
	{
		//TIMER PARA MEDIR O TEMPO DA ABERTURA
		timer = SGTimer(1500)
		state = 0

		//FUNDO AMARELO
		gameManager?.windowManager?.setBackgroundColor(CGColor(red: 1, green: 1, blue: 0, alpha: 1))

		//CRIA O SPRITE NO CENTRO DA TELA. O TAMANHO DE REPOUSO E PROPORCIONAL A
		//TELA (60% da largura ou da altura, o que couber) E A ENTRADA COMECA 6X
		//MAIOR QUE ELE — ASSIM A ABERTURA E IGUAL EM QUALQUER IPHONE
		guard let window = gameManager?.windowManager else { return }
		let largura = Double(window.getResolutionWidth())
		let altura = Double(window.getResolutionHeight())

		let logo = createSprite(Resources.image("spr_produtors"), 1, 1)
		zoomAlvo = min(largura * 0.6 / Double(logo.frameWidth),
		               altura * 0.6 / Double(logo.frameHeight))
		//22 QUADROS DE ENCOLHIMENTO, O MESMO NUMERO DO PORTE ORIGINAL (6 -> 0.5
		//de 0.25 em 0.25)
		passoZoom = zoomAlvo * 5 / 22
		logo.position.setXY(largura / 2, altura / 2)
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

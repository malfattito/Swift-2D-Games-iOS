//Porte da CenaControles do repo Java: mostra a tela de controles; ESC volta ao
//menu.

import CoreGraphics
import SGames2D

final class CenaControles: SGLevel
{
	private var sprite: SGSprite?

	override func initScene()
	{
		//FUNDO AZUL
		gameManager?.windowManager?.setBackgroundColor(CGColor(red: 0, green: 0, blue: 1, alpha: 1))

		guard let window = gameManager?.windowManager else { return }

		//A AREA DE DESENHO E A TELA DO APARELHO: A ARTE NASCE EM PROPORCAO DELA,
		//NUNCA COM ZOOM FIXO
		let largura = Double(window.getResolutionWidth())
		let altura = Double(window.getResolutionHeight())

		//CRIA O SPRITE NO CENTRO DA TELA. O ZOOM E O MENOR ENTRE O QUE CABE NA
		//LARGURA E O QUE CABE NA ALTURA (95% de cada uma), ENTAO A ARTE APARECE
		//INTEIRA E COM A MESMA PROPORCAO EM QUALQUER IPHONE
		let arte = createSprite(Resources.image("controls"), 1, 1)
		let zoom = min(largura * 0.95 / Double(arte.frameWidth),
		               altura * 0.95 / Double(arte.frameHeight))
		arte.zoom.setXY(zoom, zoom)
		arte.position.setXY(largura / 2, altura / 2)
		sprite = arte
	}

	override func execute()
	{
		//UM TOQUE VOLTA AO MENU
		if gameManager?.touchScreen.tapped() ?? false
		{
			irParaCena(.menu)
		}
	}
}

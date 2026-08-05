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

		//CRIA O SPRITE NO CENTRO DA TELA
		let arte = createSprite(Resources.image("controls"), 1, 1)
		arte.zoom.setXY(0.5, 0.5)
		arte.position.setX(Double(window.width) / 2)
		arte.position.setY(Double(window.height) / 2)
		sprite = arte
	}

	override func execute()
	{
		guard let input = gameManager?.inputManager else { return }

		//ESC VOLTA AO MENU
		if input.keyTyped(SGInputManager.KEY_ESCAPE)
		{
			irParaCena(.menu)
			return
		}
	}
}

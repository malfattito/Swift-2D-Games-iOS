//Porte da CenaCreditos do repo Java: a arte dos creditos sobe da base ate o
//topo em 8 segundos; ao terminar, ou com ESC, volta ao menu.

import CoreGraphics
import SGames2D

final class CenaCreditos: SGLevel
{
	private var sprite: SGSprite?

	override func initScene()
	{
		//FUNDO AZUL
		gameManager?.windowManager?.setBackgroundColor(CGColor(red: 0, green: 0, blue: 1, alpha: 1))

		guard let window = gameManager?.windowManager else { return }

		//CRIA O SPRITE ABAIXO DA TELA E O MANDA SUBIR ATE SUMIR NO TOPO
		let arte = createSprite(Resources.image("spr_credits"), 1, 1)
		arte.zoom.setXY(0.5, 0.5)
		arte.position.setX(Double(window.width) / 2)
		arte.position.setY(Double(window.height) + Double(arte.frameHeight) / 2 * arte.zoom.getY())
		arte.moveTo(8000, SGVector2D(arte.position.getX(),
		                             -Double(arte.frameHeight) / 2 * arte.zoom.getY()))
		sprite = arte
	}

	override func execute()
	{
		guard let sprite = sprite, let input = gameManager?.inputManager else { return }

		//SE O MOVIMENTO ACABOU, VOLTA AO MENU
		if sprite.isMoveEnded()
		{
			irParaCena(.menu)
			return
		}

		//ESC TAMBEM VOLTA AO MENU
		if input.keyTyped(SGInputManager.KEY_ESCAPE)
		{
			irParaCena(.menu)
			return
		}
	}
}

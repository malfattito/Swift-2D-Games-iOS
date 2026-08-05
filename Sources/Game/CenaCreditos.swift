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

		//A AREA DE DESENHO E A TELA DO APARELHO: A ARTE NASCE EM PROPORCAO DELA,
		//NUNCA COM ZOOM FIXO
		let largura = Double(window.getResolutionWidth())
		let altura = Double(window.getResolutionHeight())

		//CRIA O SPRITE ABAIXO DA TELA E O MANDA SUBIR ATE SUMIR NO TOPO. AQUI O
		//ZOOM SO PRECISA CABER NA LARGURA (90% dela) — A ALTURA E PERCORRIDA
		//PELA ROLAGEM
		let arte = createSprite(Resources.image("spr_credits"), 1, 1)
		let zoom = largura * 0.9 / Double(arte.frameWidth)
		arte.zoom.setXY(zoom, zoom)
		arte.position.setX(largura / 2)
		arte.position.setY(altura + Double(arte.frameHeight) / 2 * arte.zoom.getY())
		arte.moveTo(8000, SGVector2D(arte.position.getX(),
		                             -Double(arte.frameHeight) / 2 * arte.zoom.getY()))
		sprite = arte
	}

	override func execute()
	{
		guard let sprite = sprite else { return }

		//SE O MOVIMENTO ACABOU, VOLTA AO MENU
		if sprite.isMoveEnded()
		{
			irParaCena(.menu)
			return
		}

		//UM TOQUE TAMBEM VOLTA AO MENU
		if gameManager?.touchScreen.tapped() ?? false
		{
			irParaCena(.menu)
		}
	}
}

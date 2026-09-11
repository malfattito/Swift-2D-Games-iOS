//Porte da CenaCreditos do repo Java: a arte dos creditos sobe da base ate o
//topo em 8 segundos; ao terminar, ou com um toque, volta ao menu.

import SGames2D

final class CenaCreditos: SGLevel
{
	private var sprite: SGSprite?

	//A ARTE (1281x651) A 1.35x OCUPA ~90% DA LARGURA DO DESIGN
	private let zoomArte = 1.35

	override func initScene()
	{
		//FUNDO AZUL
		setBackgroundColor(SGColor(red: 0, green: 0, blue: 1))

		guard let viewport = viewport else { return }

		//CRIA O SPRITE ABAIXO DO DESIGN E O MANDA SUBIR ATE SUMIR NO TOPO
		let arte = createSprite(Resources.image("spr_credits"), 1, 1)
		arte.zoom.setXY(zoomArte, zoomArte)
		let meiaAltura = Double(arte.frameHeight) / 2 * zoomArte
		arte.position.setXY(viewport.center.x, viewport.height + meiaAltura)
		arte.moveTo(8000, SGVector2D(viewport.center.x, -meiaAltura))
		sprite = arte
	}

	//A ACAO "voltar" (botao B, ESC) TAMBEM VOLTA AO MENU
	override func onBack() -> Bool
	{
		irParaCena(.menu)
		return true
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

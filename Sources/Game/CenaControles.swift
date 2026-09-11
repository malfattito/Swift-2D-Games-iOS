//Porte da CenaControles do repo Java: mostra a tela de controles; um toque
//volta ao menu.

import SGames2D

final class CenaControles: SGLevel
{
	private var sprite: SGSprite?

	//A ARTE (1571x742) A 1.15x CABE NO DESIGN COM MARGEM
	private let zoomArte = 1.15

	override func initScene()
	{
		//FUNDO AZUL
		setBackgroundColor(SGColor(red: 0, green: 0, blue: 1))

		guard let viewport = viewport else { return }

		//CRIA O SPRITE NO CENTRO DO DESIGN
		let arte = createSprite(Resources.image("controls"), 1, 1)
		arte.zoom.setXY(zoomArte, zoomArte)
		arte.position = viewport.center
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
		//UM TOQUE VOLTA AO MENU
		if gameManager?.touchScreen.tapped() ?? false
		{
			irParaCena(.menu)
		}
	}
}

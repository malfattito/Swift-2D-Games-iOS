//Demonstracao da camada isometrica. O jogo de amostra nao usa esta projecao; a
//cena existe so para exercita-la e verifica-la. Um toque volta ao menu.

import SGames2D

final class CenaIso: SGLevel
{
	private var layer: SGIsoLayer?

	override func initScene()
	{
		setBackgroundColor(SGColor(red: 0.06, green: 0.08, blue: 0.10))

		//O MESMO TILESET E MAPA DO JOGO, PROJETADOS EM LOSANGOS, A 2X PELA CAMERA
		let camada = createIsoLayer(Resources.image("spr_elements"),
		                            Resources.image("lay_level", "bmp"),
		                            coresDoMapa(), SGVector2D(32, 32), true)
		//O TOPO DO LOSANGO DA CELULA (0, 0) NO MEIO DA LARGURA DO MUNDO
		camada.offset.setXY(480, 20)
		camada.snapOffset()
		layer = camada

		//A CAMERA MOSTRA UM MUNDO DE 960x540, COMO NO JOGO
		camera?.zoom = 2
		camera?.lookAt(SGVector2D(480, 270))
	}

	//A ACAO "voltar" (botao B, ESC) TAMBEM VOLTA AO MENU
	override func onBack() -> Bool
	{
		irParaCena(.menu)
		return true
	}

	override func execute()
	{
		if gameManager?.touchScreen.tapped() ?? false
		{
			irParaCena(.menu)
		}
	}
}

//Demonstracao da camada isometrica (Fase 4). O jogo de amostra nao usa esta
//projecao; a cena existe so para exercita-la e verifica-la. ESC volta ao menu.

import CoreGraphics
import SGames2D

final class CenaIso: SGLevel
{
	private var layer: SGIsoLayer?

	override func initScene()
	{
		gameManager?.windowManager?.setBackgroundColor(CGColor(red: 0.06, green: 0.08, blue: 0.10, alpha: 1))

		//O MESMO TILESET E MAPA DO JOGO, PROJETADOS EM LOSANGOS
		let camada = createIsoLayer(Resources.image("spr_elements"),
		                            Resources.image("lay_level", "bmp"),
		                            coresDoMapa(), SGVector2D(32, 32), true)
		//DESLOCA PARA O MAPA CAIR NO MEIO DA TELA
		camada.offset.setXY(400, 40)
		layer = camada
	}

	override func execute()
	{
		if gameManager?.inputManager?.keyTyped(SGInputManager.KEY_ESCAPE) ?? false
		{
			irParaCena(.menu)
		}
	}
}

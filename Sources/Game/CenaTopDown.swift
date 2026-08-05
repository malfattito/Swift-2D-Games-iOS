//Demonstracao da camada top-down com perspectiva, estilo GTA 1 (Fase 4). Uma
//cidadezinha - ruas, quarteroes de predios de varias alturas - e um carro que
//sobe a avenida central. O carro e um ATOR da camada: ela o desenha na sua
//profundidade, entao um predio mais proximo da camera o encobre e um mais
//distante fica atras. ESC volta ao menu.

import CoreGraphics
import SGames2D

final class CenaTopDown: SGLevel
{
	//Indices do tileset bld_tiles.png
	private let RUA = 0
	private let PAREDE = 2
	private let TELHADO_VERDE = 3
	private let TELHADO_LARANJA = 4
	private let TELHADO_ARDOSIA = 5

	//Um quarteirao: retangulo de celulas, altura em andares e cor do telhado
	private struct Quarteirao
	{
		let col: Int, lin: Int, larg: Int, comp: Int, andares: Int, telhado: Int
	}

	private var cidade: SGTopDownLayer?
	private var carro: SGSprite?

	override func initScene()
	{
		gameManager?.windowManager?.setBackgroundColor(CGColor(red: 0.10, green: 0.10, blue: 0.12, alpha: 1))

		let colunas = 25
		let linhas = 19

		//CHAO VAZIO, TODO DE RUA
		let mapa = createTopDownLayer(Resources.image("bld_tiles"),
		                              SGVector2D(Double(colunas), Double(linhas)),
		                              SGVector2D(32, 32), true)
		for coluna in 0 ..< colunas
		{
			for linha in 0 ..< linhas
			{
				mapa.setFrameIndexByCell(coluna, linha, RUA)
			}
		}

		//PAREDE UNICA PARA TODOS OS PREDIOS; PERSPECTIVA MODERADA
		mapa.setWallFrameIndex(PAREDE)
		mapa.setPerspective(0.16)

		//QUARTEROES DOS DOIS LADOS, DEIXANDO A AVENIDA CENTRAL (colunas 11-13) LIVRE
		let quarteiroes = [
			Quarteirao(col: 2,  lin: 2,  larg: 3, comp: 3, andares: 4, telhado: TELHADO_VERDE),
			Quarteirao(col: 7,  lin: 3,  larg: 3, comp: 3, andares: 6, telhado: TELHADO_LARANJA),
			Quarteirao(col: 16, lin: 2,  larg: 3, comp: 4, andares: 8, telhado: TELHADO_ARDOSIA),
			Quarteirao(col: 21, lin: 4,  larg: 2, comp: 3, andares: 5, telhado: TELHADO_VERDE),
			Quarteirao(col: 3,  lin: 12, larg: 3, comp: 3, andares: 3, telhado: TELHADO_LARANJA),
			Quarteirao(col: 8,  lin: 13, larg: 3, comp: 3, andares: 5, telhado: TELHADO_VERDE),
			Quarteirao(col: 16, lin: 12, larg: 3, comp: 4, andares: 7, telhado: TELHADO_ARDOSIA)
		]

		for q in quarteiroes
		{
			for coluna in q.col ..< (q.col + q.larg)
			{
				for linha in q.lin ..< (q.lin + q.comp)
				{
					//O telhado usa o tile do chao da celula; a altura levanta o predio
					mapa.setFrameIndexByCell(coluna, linha, q.telhado)
					mapa.setHeightByCell(coluna, linha, q.andares)
				}
			}
		}

		//O CARRO: ATOR DE CHAO, DESENHADO PELA CAMADA NA SUA PROFUNDIDADE
		let veiculo = createSprite(Resources.image("car"), 1, 1)
		veiculo.autoRender = false           //quem desenha e a camada, intercalado
		veiculo.position.setXY(400, 640)     //comeca embaixo, na avenida central
		mapa.setActors([veiculo])

		carro = veiculo
		cidade = mapa
	}

	override func execute()
	{
		//O CARRO SOBE A AVENIDA E REAPARECE EMBAIXO (nariz apontando para cima)
		if let carro = carro
		{
			carro.position.setY(carro.position.getY() - 4)
			if carro.position.getY() < -40
			{
				carro.position.setY(640)
			}
		}

		if gameManager?.inputManager?.keyTyped(SGInputManager.KEY_ESCAPE) ?? false
		{
			irParaCena(.menu)
		}
	}
}

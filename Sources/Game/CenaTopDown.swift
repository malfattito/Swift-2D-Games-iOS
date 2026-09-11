//Demonstracao da camada top-down com perspectiva, estilo GTA 1. Uma
//cidadezinha - ruas, quarteroes de predios de varias alturas - e um carro que
//sobe a avenida central. O carro e um ATOR da camada: ela o desenha na sua
//profundidade, entao um predio mais proximo da camera o encobre e um mais
//distante fica atras. Um toque volta ao menu.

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

	//A CIDADE: 25x19 CELULAS DE 32 = 800x608 DE MUNDO
	private let colunas = 25
	private let linhas = 19
	private let cidadeCentro = SGVector2D(400, 304)
	private let avenidaX = 400.0
	private let carroInicioY = 640.0
	private let carroFimY = -40.0

	private var cidade: SGTopDownLayer?
	private var carro: SGSprite?

	override func initScene()
	{
		setBackgroundColor(SGColor(red: 0.10, green: 0.10, blue: 0.12))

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
			Quarteirao(col: 2, lin: 2, larg: 3, comp: 3, andares: 4, telhado: TELHADO_VERDE),
			Quarteirao(col: 7, lin: 3, larg: 3, comp: 3, andares: 6, telhado: TELHADO_LARANJA),
			Quarteirao(col: 16, lin: 2, larg: 3, comp: 4, andares: 8, telhado: TELHADO_ARDOSIA),
			Quarteirao(col: 21, lin: 4, larg: 2, comp: 3, andares: 5, telhado: TELHADO_VERDE),
			Quarteirao(col: 3, lin: 12, larg: 3, comp: 3, andares: 3, telhado: TELHADO_LARANJA),
			Quarteirao(col: 8, lin: 13, larg: 3, comp: 3, andares: 5, telhado: TELHADO_VERDE),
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
		veiculo.position.setXY(avenidaX, carroInicioY)   //comeca embaixo, na avenida central
		mapa.setActors([veiculo])

		carro = veiculo
		cidade = mapa

		//A CAMERA ENQUADRA A CIDADE INTEIRA (800x608 a 1.6x = 1280x973 no design)
		camera?.zoom = 1.6
		camera?.lookAt(cidadeCentro)
	}

	//A ACAO "voltar" (botao B, ESC) TAMBEM VOLTA AO MENU
	override func onBack() -> Bool
	{
		irParaCena(.menu)
		return true
	}

	override func execute()
	{
		//O CARRO SOBE A AVENIDA E REAPARECE EMBAIXO (nariz apontando para cima)
		if let carro = carro
		{
			carro.position.setY(carro.position.getY() - 4)
			if carro.position.getY() < carroFimY
			{
				carro.position.setY(carroInicioY)
			}
		}

		if gameManager?.touchScreen.tapped() ?? false
		{
			irParaCena(.menu)
		}
	}
}

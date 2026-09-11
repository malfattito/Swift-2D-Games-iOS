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

		//CRIA O SPRITE NO CENTRO DO DESIGN, UM POUCO ACIMA, PARA O TEXTO
		let arte = createSprite(Resources.image("controls"), 1, 1)
		arte.zoom.setXY(zoomArte, zoomArte)
		arte.position = SGVector2D(viewport.center.x, viewport.center.y - 60)
		sprite = arte

		//COMO SE JOGA CADA MODALIDADE, EM TEXTO
		let linhas = [
			"Shooter: incline para mover o aviao, toque para atirar",
			"Gato: incline para correr, toque para pular",
			"Isometrico: toque numa celula para ir ate ela, incline para andar",
			"Cidade: incline para virar, segure o dedo para acelerar  -  dois dedos calibram"
		]
		for (index, linha) in linhas.enumerated()
		{
			let texto = SGTextNode(linha, style: SGTextStyle.caption.with(fontSize: 28, align: .center))
			texto.position = SGVector2D(viewport.center.x, Double(viewport.safeRect.maxY) - 180 + Double(index) * 36)
			root.add(texto)
		}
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

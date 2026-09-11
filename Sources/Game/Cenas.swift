//Fluxo de cenas. No repo Java a troca era por indice inteiro cravado na ordem
//de registro (setCurrentLevel(1), (2), (5)...), com ate uma cena duplicada so
//para os numeros baterem. Aqui as cenas viram um enum: a ordem de registro no
//main segue o rawValue, e o codigo do jogo troca de cena pelo nome.
//
//A amostra espelha o example/ do motor Dart: um menu e quatro modalidades de
//jogo (shooter vertical, plataforma horizontal, mundo isometrico e cidade
//top-down), todas controladas pelo acelerometro e pelo toque na tela.

import SGames2D

enum Cena: Int, CaseIterable
{
	case abertura = 0
	case menu = 1
	//Shooter vertical: inclinar move o aviao, tocar atira
	case game = 2
	case creditos = 3
	case controles = 4
	//Mundo isometrico: tocar numa celula anda ate ela, inclinar anda direto
	case iso = 5
	//Cidade top-down: inclinar vira o carro, segurar o dedo acelera
	case topdown = 6
	//Plataforma horizontal: inclinar corre, tocar pula
	case gato = 7

	//A chave tipada da cena no gerenciador (o rawValue so ordena o registro)
	var key: SGSceneKey { return SGSceneKey(String(describing: self)) }
}

//A paleta de cores do mapa lay_level.bmp, compartilhada pelas cenas que usam a
//camada de tiles (a mesma do CenaGame)
func coresDoMapa() -> [SGColorIndex]
{
	return [
		SGColorIndex(0, 0, 0, 0),
		SGColorIndex(1, 255, 0, 0),
		SGColorIndex(2, 0, 255, 0),
		SGColorIndex(4, 0, 0, 255),
		SGColorIndex(5, 255, 255, 0),
		SGColorIndex(6, 0, 255, 255),
		SGColorIndex(7, 255, 0, 255),
		SGColorIndex(8, 255, 255, 255),
		SGColorIndex(9, 175, 0, 0),
		SGColorIndex(10, 0, 175, 0)
	]
}

extension SGLevel
{
	//Pede a troca de cena pelo nome; acontece no inicio do proximo quadro,
	//depois da pre-carga da cena de destino (e da metade da transicao)
	func irParaCena(_ cena: Cena, transition: SGSceneTransition = .none)
	{
		gameManager?.scenes.switchTo(cena.key, transition: transition)
	}

	//A inclinacao do aparelho como leitura da cena: o SGTilt e registrado pelo
	//host em inputSources; sem ele (testes, Mac) nao ha o que calibrar
	var inclinacao: SGTilt?
	{
		return gameManager?.inputSources.compactMap { $0 as? SGTilt }.first
	}

	//UM TOQUE COM DOIS DEDOS CALIBRA A INCLINACAO: A POSICAO ATUAL DO APARELHO
	//PASSA A SER O "PARADO". Comum as quatro modalidades; devolve true no passo
	//em que calibrou
	@discardableResult
	func trataCalibracao() -> Bool
	{
		guard let engine = gameManager, engine.touchScreen.twoFingerTapped() else { return false }
		inclinacao?.calibrate()
		engine.haptics.play(.selection)
		return true
	}

	//A dica padrao de controles das modalidades, conforme o que esta ligado
	func dicaDeControle(_ toque: String) -> String
	{
		let caps = gameManager?.input.capabilities ?? SGInputCapabilities()
		if caps.prefersFocusNavigation
		{
			return "Direcional move, A confirma, B volta"
		}
		return "Incline para mover, \(toque)  -  dois dedos calibram"
	}
}

//Fluxo de cenas. No repo Java a troca era por indice inteiro cravado na ordem
//de registro (setCurrentLevel(1), (2), (5)...), com ate uma cena duplicada so
//para os numeros baterem. Aqui as cenas viram um enum: a ordem de registro no
//main segue o rawValue, e o codigo do jogo troca de cena pelo nome.

import SGames2D

enum Cena: Int, CaseIterable
{
	case abertura = 0
	case menu = 1
	case game = 2
	case creditos = 3
	case controles = 4
	//Demonstracoes de capacidade do motor, fora do fluxo do menu
	case iso = 5
	case topdown = 6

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
}

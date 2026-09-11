//Os tiles da cidade top-down (MakeMeDev, "Junior"), portados do
//topdown/city_tiles.dart do example/ do motor Dart: a folha de 8x5 quadros de
//96 px, a paleta do mapa de chao, a paleta de alturas (andares em tons de
//cinza), a parede de cada telhado e os quadros que bloqueiam o carro.

import Foundation
import SGames2D

enum CidadeTiles
{
	static let pasta = "topdown"
	static var folha: URL { return Resources.image("spr_game_tiles", folder: pasta) }
	static var chao: URL { return Resources.image("spr_game_junior_ground", folder: pasta) }
	static var alturas: URL { return Resources.image("spr_game_junior_height", folder: pasta) }
	static var carro: URL { return Resources.image("spr_game_car_00", folder: pasta) }
	static var todas: [URL] { return [folha, chao, alturas, carro] }

	static let tamanho = 96.0
	static let perspectiva = 0.10
	static let andaresMaximos = 21
	static let colunasDaFolha = 8
	static let linhasDaFolha = 5

	//Quadros da folha
	static let agua = 0, areia = 1, grama = 2, parque = 3
	static let ruaH = 4, ruaV = 5, cruzamento = 6, calcada = 7
	static let telhadoCinza = 8, telhadoVermelho = 9, telhadoAzul = 10, telhadoVerde = 11
	static let telhadoCasa = 12, telhadoHeliponto = 13
	static let faixaH = 14, faixaV = 15
	static let paredeCinza = 16, paredeVermelha = 17, paredeAzul = 18, paredeVerde = 19
	static let paredeCasa = 20
	static let ponteH = 21, ponteV = 22
	static let telhadoCasa2 = 23, telhadoCasa3 = 24
	static let paredeCasa2 = 25, paredeCasa3 = 26
	static let ponteHSobe = 27, ponteHDesce = 28
	static let ponteVEsquerda = 29, ponteVDireita = 30
	static let quebraMar = 31

	static let paletaDoChao = [
		SGColorIndex(agua, 30, 110, 200),
		SGColorIndex(areia, 230, 210, 140),
		SGColorIndex(grama, 80, 170, 90),
		SGColorIndex(parque, 40, 120, 60),
		SGColorIndex(quebraMar, 210, 205, 190),
		SGColorIndex(ruaH, 70, 70, 78),
		SGColorIndex(ruaV, 110, 110, 120),
		SGColorIndex(cruzamento, 200, 200, 210),
		SGColorIndex(faixaH, 120, 200, 210),
		SGColorIndex(faixaV, 200, 120, 210),
		SGColorIndex(calcada, 160, 156, 148),
		SGColorIndex(ponteH, 150, 110, 90),
		SGColorIndex(ponteV, 110, 150, 90),
		SGColorIndex(ponteHSobe, 150, 110, 60),
		SGColorIndex(ponteHDesce, 120, 90, 60),
		SGColorIndex(ponteVEsquerda, 80, 150, 90),
		SGColorIndex(ponteVDireita, 70, 120, 70),
		SGColorIndex(telhadoCinza, 190, 190, 195),
		SGColorIndex(telhadoVermelho, 200, 80, 60),
		SGColorIndex(telhadoAzul, 70, 130, 200),
		SGColorIndex(telhadoVerde, 90, 170, 120),
		SGColorIndex(telhadoCasa, 230, 150, 70),
		SGColorIndex(telhadoCasa2, 190, 90, 80),
		SGColorIndex(telhadoCasa3, 150, 170, 190),
		SGColorIndex(telhadoHeliponto, 240, 240, 120)
	]

	//Andares em tons de cinza: n andares = (12n, 12n, 12n)
	static var paletaDeAlturas: [SGColorIndex]
	{
		return (0 ..< andaresMaximos).map { SGColorIndex($0, $0 * 12, $0 * 12, $0 * 12) }
	}

	static let paredePorTelhado: [Int: Int] = [
		telhadoCinza: paredeCinza,
		telhadoVermelho: paredeVermelha,
		telhadoAzul: paredeAzul,
		telhadoVerde: paredeVerde,
		telhadoCasa: paredeCasa,
		telhadoCasa2: paredeCasa2,
		telhadoCasa3: paredeCasa3,
		telhadoHeliponto: paredeCinza
	]

	static let bloqueiam: Set<Int> = [agua, quebraMar]
	static let ruas: Set<Int> = [ruaH, ruaV, cruzamento, faixaH, faixaV, ponteH, ponteV,
	                             ponteHSobe, ponteHDesce, ponteVEsquerda, ponteVDireita]

	static func projecao() -> SGTopDownProjection
	{
		return SGTopDownProjection(perspective: perspectiva, wallFrame: paredeCinza, wallForRoof: paredePorTelhado)
	}
}

//Registro das cenas, na ordem do enum Cena (o rawValue e o indice de registro).
//Espelha o registerScenes do main.swift do desktop, sem a parte de janela/menu
//que era macOS.

import SGames2D

func registerScenes(_ engine: SGEngine)
{
	//As cenas foram calibradas por quadro de 33 ms (velocidades "por quadro":
	//+20 px do inimigo, o passo de zoom da abertura). Com o passo fixo de
	//1/30 s elas andam igual em qualquer tela; as modalidades novas (gato,
	//iso, top-down) ja usam unidades por segundo. Ao migrar o shooter e a
	//abertura, subir para 1/60.
	engine.fixedDeltaTime = 1.0 / 30.0

	//Registro por chave tipada, na ordem do enum (setCurrentLevel(indice)
	//continua valendo por essa ordem)
	engine.scenes.registerInstance(Cena.abertura.key, CenaAbertura())
	engine.scenes.registerInstance(Cena.menu.key, CenaMenu())
	engine.scenes.registerInstance(Cena.game.key, CenaGame())
	engine.scenes.registerInstance(Cena.creditos.key, CenaCreditos())
	engine.scenes.registerInstance(Cena.controles.key, CenaControles())
	engine.scenes.registerInstance(Cena.iso.key, CenaIso())
	engine.scenes.registerInstance(Cena.topdown.key, CenaTopDown())
	engine.scenes.registerInstance(Cena.gato.key, CenaGato())
}

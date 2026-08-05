//Registro das cenas, na ordem do enum Cena (o rawValue e o indice de registro).
//Espelha o registerScenes do main.swift do desktop, sem a parte de janela/menu
//que era macOS.

import SGames2D

func registerScenes(_ engine: SGEngine)
{
	engine.addLevel(CenaAbertura())   //Cena.abertura  = 0
	engine.addLevel(CenaMenu())       //Cena.menu      = 1
	engine.addLevel(CenaGame())       //Cena.game      = 2
	engine.addLevel(CenaCreditos())   //Cena.creditos  = 3
	engine.addLevel(CenaControles())  //Cena.controles = 4
	//Demonstracoes de capacidade do motor, fora do menu (Fase 4)
	engine.addLevel(CenaIso())        //Cena.iso       = 5
	engine.addLevel(CenaTopDown())    //Cena.topdown   = 6
}

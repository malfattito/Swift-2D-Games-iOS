//Porte da CenaGame do repo Java: o shoot-'em-up completo. Mantido o estilo do
//jogo (portugues, comentarios em maiusculas) do original.

import CoreGraphics
import Foundation
import SGames2D

final class CenaGame: SGLevel
{
	//DECLARA OS OBJETOS VISUAIS DA CENA
	private var aviao: SGSprite?
	private var botaoSair: SGSprite?
	private var layer: SGOrthoLayer?
	private var vetInimigos: [SGSprite] = []
	private var vetTiros: [SGSprite] = []
	private var vetExplosoes: [SGSprite] = []
	private var tempoNovoInimigo = SGTimer(1000)
	private var tempoTiro = SGTimer(300)
	private var tempoInvencivel = SGTimer(0)
	private var totalVidas = 3
	private var pontosStr = "0000"
	private var pontos = 0
	private var pontosTemporarios = 0
	private var gameOver = false
	private var musica: SGMusic?
	private var effect: SGSoundEffect?
	private var shot: SGSoundEffect?
	private var boom: SGSoundEffect?
	private var hit: SGSoundEffect?
	private var click: SGSoundEffect?

	override func initScene()
	{
		//REINICIA OS ATRIBUTOS PARA O INICIO DE UM NOVO JOGO
		reiniciaGame()

		//CARREGA O EFEITO DE SOM
		effect = SGSoundManager.loadSoundEffect(Resources.sound("engine", "wav"))
		shot = SGSoundManager.loadSoundEffect(Resources.sound("SHOT", "wav"))
		boom = SGSoundManager.loadSoundEffect(Resources.sound("boom", "wav"))
		hit = SGSoundManager.loadSoundEffect(Resources.sound("hit", "wav"))
		click = SGSoundManager.loadSoundEffect(Resources.sound("click", "wav"))

		//CARREGA A MUSICA DO JOGO
		musica = SGSoundManager.loadMusic(Resources.sound("DangerZone", "mp3"))
		musica?.setNumberOfLoops(-1)

		//REPRODUCAO SONORA
		musica?.play()
		effect?.setVolume(40)
		effect?.loop()

		//CRIA O SPRITE, CARREGA A IMAGEM E CONFIGURA COMO FALSE A VISUALIZACAO
		createSprite(Resources.image("spr_enemy"), 1, 3).visible = false
		createSprite(Resources.image("spr_shot"), 1, 1).visible = false
		createSprite(Resources.image("spr_bigexplosion"), 2, 4).visible = false

		//REINICIA AS LISTAS
		vetInimigos = []
		vetTiros = []
		vetExplosoes = []

		//INICIALIZA OS TIMERS
		tempoNovoInimigo = SGTimer(1000)
		tempoTiro = SGTimer(300)
		tempoInvencivel = SGTimer(0)

		//COR DE FUNDO DA CENA
		gameManager?.windowManager?.setBackgroundColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))

		//CRIA O SPRITE DO JOGADOR E ADICIONA A ANIMACAO
		let jogador = createSprite(Resources.image("spr_airplane"), 1, 4)
		jogador.addAnimation(15, true, 0, 1, 2)
		jogador.position.setXY(400, 500)
		aviao = jogador

		//CRIA A CAMADA DO JOGO
		let vetCores: [SGColorIndex] = [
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

		let camada = createOrthoLayer(Resources.image("spr_elements"),
		                              Resources.image("lay_level", "bmp"),
		                              vetCores, SGVector2D(32, 32), true)
		camada.setSpeed(SGVector2D(0, 10))
		layer = camada

		//BOTAO DE ENCERRAR NO CANTO SUPERIOR ESQUERDO: DUAS ANIMACOES DE UM
		//QUADRO (NORMAL E DESTACADO), COMO OS BOTOES DO MENU. CRIADO POR ULTIMO
		//PARA FICAR POR CIMA DOS DEMAIS SPRITES
		let sair = createSprite(Resources.image("btn_exit"), 2, 1)
		sair.addAnimation(1, true, 0)
		sair.addAnimation(1, true, 1)
		sair.zoom.setXY(0.25, 0.25)
		sair.position.setXY(margemBotao + Double(sair.frameWidth) * sair.zoom.getX() / 2,
		                    margemBotao + Double(sair.frameHeight) * sair.zoom.getY() / 2)
		botaoSair = sair
	}

	//MARGEM DO BOTAO DE ENCERRAR ATE O CANTO DA TELA
	private let margemBotao = 20.0

	private func configuraPontos()
	{
		if pontosTemporarios > 0
		{
			pontos += 1
			pontosTemporarios -= 1
		}

		pontosStr = "\((pontos % 10000) / 1000)"
		pontosStr += "\((pontos % 1000) / 100)"
		pontosStr += "\((pontos % 100) / 10)"
		pontosStr += "\(pontos % 10)"
	}

	//RESCREVE O METODO DE DESENHO DA CENA
	override func render()
	{
		super.render()

		guard let window = gameManager?.windowManager else { return }
		let amarelo = CGColor(red: 1, green: 1, blue: 0, alpha: 1)

		//AS VIDAS FICAM A DIREITA DO BOTAO DE ENCERRAR, PARA NAO SOBREPOR
		window.drawString("VIDAS: \(totalVidas)", 210, 50, size: 24, color: amarelo)
		window.drawString(pontosStr, 650, 50, size: 24, color: amarelo)

		//A MENSAGEM PRECISA SER ESCRITA AQUI: O QUE E DESENHADO EM execute()
		//E APAGADO PELA LIMPEZA DA TELA ANTES DA CENA SER DESENHADA
		if gameOver
		{
			window.drawString("GAME OVER! - PRESS ENTER...", 200, 300, size: 24, color: amarelo)
		}
	}

	private func testaGameOver() -> Bool { return gameOver }

	//O PONTO CAI DENTRO DA CAIXA DO BOTAO DE ENCERRAR? (CENTRO EM position,
	//MEIA-EXTENSAO PELO TAMANHO DO QUADRO VEZES O ZOOM)
	private func sobreBotaoSair(_ ponto: SGVector2D) -> Bool
	{
		guard let botao = botaoSair else { return false }

		let halfW = abs(Double(botao.frameWidth) * botao.zoom.getX()) / 2.0
		let halfH = abs(Double(botao.frameHeight) * botao.zoom.getY()) / 2.0

		return abs(ponto.getX() - botao.position.getX()) < halfW &&
		       abs(ponto.getY() - botao.position.getY()) < halfH
	}

	private func testaJogadorAtingido()
	{
		guard let aviao = aviao else { return }

		//ATUALIZA O TEMPO RESPONSAVEL PELA INVENCIBILIDADE
		tempoInvencivel.update()

		//ENQUANTO TEMPO CORRENDO AVIAO PISCA
		if !tempoInvencivel.isTimeEnded()
		{
			aviao.visible = !aviao.visible
			return
		}

		//AVIAO SEMPRE VISIVEL
		aviao.visible = true

		//TESTA A COLISAO ENTRE AVIAO E INIMIGO
		for inimigo in vetInimigos where inimigo.visible
		{
			if inimigo.collide(aviao)
			{
				hit?.play()
				totalVidas -= 1
				tempoInvencivel.restart(2000)
				inimigo.visible = false

				if totalVidas < 0
				{
					tempoInvencivel.restart(0)
					totalVidas = 0
					gameOver = true
				}

				break
			}
		}
	}

	private func testaColisaoTiros()
	{
		for inimigo in vetInimigos
		{
			for tiro in vetTiros
			{
				if inimigo.visible && tiro.visible && tiro.collide(inimigo)
				{
					boom?.play()
					pontosTemporarios += 50
					criaExplosao(Int(inimigo.position.getX()), Int(inimigo.position.getY()))
					inimigo.visible = false
					tiro.visible = false
					break
				}
			}
		}
	}

	private func atualizaInimigos()
	{
		guard let window = gameManager?.windowManager else { return }

		for inimigo in vetInimigos
		{
			inimigo.position.setX(inimigo.position.getX() + 20 * inimigo.direction.getX())
			inimigo.position.setY(inimigo.position.getY() + 20 * inimigo.direction.getY())

			//SE JA SAIU DA TELA, SETA A VISIBILIDADE DO SPRITE COMO FALSO
			if inimigo.position.getX() < -Double(inimigo.frameWidth) ||
			   inimigo.position.getX() > Double(window.width + inimigo.frameWidth) ||
			   inimigo.position.getY() > Double(window.height + inimigo.frameHeight)
			{
				inimigo.visible = false
			}
		}
	}

	private func updateTiros()
	{
		for tiro in vetTiros
		{
			tiro.position.setY(tiro.position.getY() + 10 * tiro.direction.getY())

			if tiro.position.getY() < -Double(tiro.imageHeight)
			{
				tiro.visible = false
			}
		}
	}

	private func updateExplosoes()
	{
		for explosao in vetExplosoes
		{
			if explosao.getCurrentAnimation()?.isEnded() ?? false
			{
				explosao.visible = false
			}
		}
	}

	private func criaExplosao(_ posX: Int, _ posY: Int)
	{
		var referencia: SGSprite? = nil

		for explosao in vetExplosoes where !explosao.visible
		{
			referencia = explosao
			explosao.visible = true
			explosao.position.setXY(Double(posX), Double(posY))
			explosao.getCurrentAnimation()?.restart()
			break
		}

		if referencia == nil
		{
			let nova = createSprite(Resources.image("spr_bigexplosion"), 2, 4)
			nova.addAnimationRange(10, false, 0, 7)
			vetExplosoes.append(nova)
			referencia = nova
		}

		referencia?.position.setXY(Double(posX), Double(posY))
	}

	private func criaTiro(_ posX: Int, _ posY: Int)
	{
		//SE TEMPO DO TIRO NAO ACABOU, RETORNA
		if !tempoTiro.isTimeEnded()
		{
			return
		}

		//REINICIALIZA O TEMPO DO TIRO
		tempoTiro.restart()
		shot?.play()

		//TENTA RECICLAR UM SPRITE DE TIRO
		var referencia: SGSprite? = nil
		for tiro in vetTiros where !tiro.visible
		{
			referencia = tiro
			tiro.visible = true
			break
		}

		//SE NAO CONSEGUIR RECICLAR, CRIA UM NOVO SPRITE
		if referencia == nil
		{
			let novo = createSprite(Resources.image("spr_shot"), 1, 1)
			vetTiros.append(novo)
			referencia = novo
		}

		//CONFIGURA A POSICAO E DIRECAO DO NOVO TIRO
		referencia?.position.setXY(Double(posX), Double(posY))
		referencia?.direction.setXY(0, -1)
	}

	private func criaInimigo()
	{
		//ATUALIZA O TEMPO CRIACAO DOS INIMIGOS
		tempoNovoInimigo.update()

		//VERIFICA SE O INTERVALO DE TEMPO JA ACABOU
		guard tempoNovoInimigo.isTimeEnded() else
		{
			return
		}

		//REINICIA O INTERVALO DE TEMPO
		tempoNovoInimigo.restart()

		//VERIFICA SE HA ALGUM SPRITE PARA REAPROVEITAR
		var referencia: SGSprite? = nil
		for inimigo in vetInimigos where !inimigo.visible
		{
			referencia = inimigo
			inimigo.visible = true
			break
		}

		//SE NAO CONSEGUIU REAPROVEITAR, CRIA UM NOVO SPRITE
		if referencia == nil
		{
			let novo = createSprite(Resources.image("spr_enemy"), 1, 4)
			novo.addAnimationRange(10, true, 0, 2)
			vetInimigos.append(novo)
			referencia = novo
		}

		guard let inimigo = referencia else { return }

		//SORTEIA UM VALOR ENTRE 0 E 2
		let valorSorteado = Int.random(in: 0 ... 2)

		//REDEFINE OS ATRIBUTOS DO SPRITE
		if valorSorteado == 0
		{
			inimigo.position.setX(0)
			inimigo.position.setY(-Double(inimigo.frameHeight))
			inimigo.direction.setX(1)
			inimigo.direction.setY(1)
		}
		else if valorSorteado == 1
		{
			inimigo.position.setX(400)
			inimigo.position.setY(-Double(inimigo.frameHeight))
			inimigo.direction.setX(0)
			inimigo.direction.setY(1)
		}
		else
		{
			inimigo.position.setX(800)
			inimigo.position.setY(-Double(inimigo.frameHeight))
			inimigo.direction.setX(-1)
			inimigo.direction.setY(1)
		}
	}

	private func reiniciaGame()
	{
		pontos = 0
		pontosTemporarios = 0
		totalVidas = 3
		gameOver = false
	}

	override func execute()
	{
		guard let engine = gameManager else { return }
		let touch = engine.touchScreen

		//DESTACA O BOTAO DE ENCERRAR ENQUANTO O DEDO ESTA SOBRE ELE
		let dedoNoBotao = touch.isTouching() && sobreBotaoSair(touch.getPosition())
		botaoSair?.setCurrentAnimation(dedoNoBotao ? 1 : 0)

		//SOMENTE O TOQUE SOBRE O BOTAO DE ENCERRAR (CANTO SUPERIOR ESQUERDO)
		//VOLTA AO MENU
		let tocouBotaoSair = touch.tapped() && sobreBotaoSair(touch.getTapPosition())

		if tocouBotaoSair
		{
			click?.play()
			musica?.stop()
			effect?.stop()
			irParaCena(.menu)
			return
		}

		atualizaInimigos()
		updateTiros()

		//SE GAME OVER OCORREU INTERROMPE A EXECUCAO DO GAME (um toque reinicia)
		if testaGameOver()
		{
			if touch.tapped()
			{
				reiniciaGame()
			}
			return
		}

		//ADICIONA UM NOVO INIMIGO AO JOGO
		criaInimigo()
		testaColisaoTiros()
		updateExplosoes()
		testaJogadorAtingido()
		configuraPontos()

		//ATUALIZA O TEMPO DO TIRO
		tempoTiro.update()

		//TESTA OS EVENTOS DE TECLA
		trataEventos()
	}

	private func trataEventos()
	{
		guard let aviao = aviao,
		      let engine = gameManager,
		      let window = engine.windowManager
		else
		{
			return
		}

		let touch = engine.touchScreen
		let accel = engine.accelerometer

		//TOCAR A TELA ATIRA (a cadencia e limitada pelo intervalo do tiro).
		//O DEDO SOBRE O BOTAO DE ENCERRAR NAO ATIRA
		if touch.isTouching() && !sobreBotaoSair(touch.getPosition())
		{
			criaTiro(Int(aviao.position.getX()),
			         Int(aviao.position.getY() - Double(aviao.frameHeight) / 2 - 16))
		}

		//INCLINAR O APARELHO MOVE O AVIAO. Em paisagem, o eixo Y do acelerometro
		//vira horizontal e o X vira vertical; a zona morta evita deriva com o
		//aparelho parado. Os SINAIS calibram a orientacao real: o eixo Y do
		//acelerometro cresce para o lado oposto ao movimento esperado na tela,
		//entao o horizontal entra invertido (sinalX = -1).
		let sensibilidade = 60.0
		let zonaMorta = 0.05
		let sinalX = -1.0
		let sinalY = 1.0
		let tiltX = abs(accel.getY()) > zonaMorta ? accel.getY() * sinalX : 0
		let tiltY = abs(accel.getX()) > zonaMorta ? accel.getX() * sinalY : 0

		aviao.position.setX(aviao.position.getX() + tiltX * sensibilidade)
		aviao.position.setY(aviao.position.getY() - tiltY * sensibilidade)

		//CASO AVIAO SAIA DOS LIMITES DA TELA, RECOLOCA DE VOLTA
		let halfW = Double(aviao.frameWidth) / 2
		let halfH = Double(aviao.frameHeight) / 2

		if aviao.position.getX() < halfW
		{
			aviao.position.setX(halfW)
		}
		else if aviao.position.getX() > Double(window.width) - halfW
		{
			aviao.position.setX(Double(window.width) - halfW)
		}

		if aviao.position.getY() < halfH
		{
			aviao.position.setY(halfH)
		}
		else if aviao.position.getY() > Double(window.height) - halfH
		{
			aviao.position.setY(Double(window.height) - halfH)
		}
	}
}

//Porte da CenaGame do repo Java: o shoot-'em-up completo. Mantido o estilo do
//jogo (portugues, comentarios em maiusculas) do original. O MUNDO tem 960x540
//(a camera a 2x o leva ao design de 1920x1080, como no motor Dart); o HUD e
//desenhado em unidades de design, dentro do safeRect do viewport.

import CoreGraphics
import Foundation
import SGames2D

final class CenaGame: SGLevel
{
	//DECLARA OS OBJETOS VISUAIS DA CENA
	private var aviao: SGSprite?
	private var botaoSair: SGSprite?
	private var layer: SGTileLayer?

	//COLISAO TIRO x INIMIGO POR GRADE UNIFORME (broad phase) EM VEZ DE TODOS
	//CONTRA TODOS; A GRADE E REMONTADA A CADA PASSO SEM ALOCAR
	private let grade = SGUniformGrid<SGSprite>(cellSize: 64)
	private var candidatos: [SGSprite] = []

	//FAISCAS DA EXPLOSAO, ALEM DA ANIMACAO: UM EMISSOR NA ARVORE DA CENA
	private let faiscas = SGParticleEmitter(maxParticles: 120, emissionRate: 0, lifeSpan: 0.5, speed: 220,
	                                        startSize: 4, endSize: 0, emitting: false)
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

	//RECORDE PERSISTIDO ENTRE EXECUCOES (SGKeyValueStore)
	private static let chaveRecorde = "recorde"
	private var recorde = 0

	//O MUNDO VISTO PELA CAMERA (960x540 a 2x) E O LAYOUT DO HUD, EM DESIGN
	private let largura = 960.0
	private let altura = 540.0
	private let zoomCamera = 2.0
	private let zoomBotaoSair = 0.45
	private let corpoHud = 48.0
	private let amarelo = SGColor.yellow

	//CONTROLES VIRTUAIS NA TELA (stick para mover, botao para atirar): escrevem
	//nas mesmas acoes que a inclinacao e um controle fisico
	private let stick = SGVirtualStick()
	private let botaoTiro = SGVirtualButton(radius: 90, key: .virtual1, label: "FOGO")

	private var musica: SGMusic?
	private var effect: SGSoundEffect?
	private var shot: SGSoundEffect?
	private var boom: SGSoundEffect?
	private var hit: SGSoundEffect?
	private var click: SGSoundEffect?

	//AS IMAGENS DA CENA SAO DECODIFICADAS ANTES DA TROCA, FORA DA THREAD
	//PRINCIPAL, ENQUANTO O MENU CONTINUA RODANDO COM A BARRA DE CARREGAMENTO
	override func preloadImages() -> [URL]
	{
		return ["spr_airplane", "spr_enemy", "spr_shot", "spr_bigexplosion", "spr_elements", "btn_exit"]
			.map { Resources.image($0) } + [Resources.image("lay_level", "bmp")]
	}

	override func initScene()
	{
		//REINICIA OS ATRIBUTOS PARA O INICIO DE UM NOVO JOGO
		reiniciaGame()

		//CARREGA OS EFEITOS DE SOM PELO NIVEL: A REFERENCIA E SOLTA EM free()
		effect = loadSound(Resources.sound("engine", "wav"))
		shot = loadSound(Resources.sound("SHOT", "wav"))
		boom = loadSound(Resources.sound("boom", "wav"))
		hit = loadSound(Resources.sound("hit", "wav"))
		click = loadSound(Resources.sound("click", "wav"))

		//CARREGA A MUSICA DO JOGO
		musica = loadMusic(Resources.sound("DangerZone", "mp3"))
		musica?.setNumberOfLoops(-1)

		//O RECORDE VEM DA PERSISTENCIA; O ORCAMENTO DE PARTICULAS, DO TIER
		recorde = storage?.int(CenaGame.chaveRecorde) ?? 0
		faiscas.budget = quality.particleBudget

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
		setBackgroundColor(.black)

		//A CAMERA MOSTRA O MUNDO DE 960x540 A PARTIR DA ORIGEM
		camera?.zoom = zoomCamera
		camera?.lookAt(SGVector2D(largura / 2, altura / 2))

		//CRIA O SPRITE DO JOGADOR E ADICIONA A ANIMACAO
		let jogador = createSprite(Resources.image("spr_airplane"), 1, 4)
		jogador.addAnimation(15, true, 0, 1, 2)
		jogador.position.setXY(largura / 2, altura - Double(jogador.frameHeight))
		aviao = jogador

		//CRIA A CAMADA DO JOGO (a paleta do mapa e compartilhada em Cenas.swift)
		let camada = createOrthoLayer(Resources.image("spr_elements"),
		                              Resources.image("lay_level", "bmp"),
		                              coresDoMapa(), SGVector2D(32, 32), true)
		camada.setSpeed(SGVector2D(0, 10))
		layer = camada

		//O EMISSOR DE FAISCAS VIVE NA ARVORE (desenhado sob a camera, por cima dos sprites)
		faiscas.clear()
		root.add(faiscas)

		//BOTAO DE ENCERRAR NO CANTO SUPERIOR ESQUERDO DO HUD: DUAS ANIMACOES DE
		//UM QUADRO (NORMAL E DESTACADO), COMO OS BOTOES DO MENU. E DESENHADO EM
		//renderHud (em design, fora da camera), POR ISSO autoRender = false
		let sair = createSprite(Resources.image("btn_exit"), 2, 1)
		sair.addAnimation(1, true, 0)
		sair.addAnimation(1, true, 1)
		sair.zoom.setXY(zoomBotaoSair, zoomBotaoSair)
		sair.autoRender = false
		botaoSair = sair
		posicionaBotaoSair()
		posicionaControles()
	}

	//STICK NO CANTO INFERIOR ESQUERDO E BOTAO DE TIRO NO INFERIOR DIREITO DA
	//ZONA SEGURA
	private func posicionaControles()
	{
		guard let safe = viewport?.safeRect else { return }
		stick.position = SGVector2D(Double(safe.minX) + 200, Double(safe.maxY) - 200)
		botaoTiro.position = SGVector2D(Double(safe.maxX) - 180, Double(safe.maxY) - 180)
	}

	//O BOTAO ENCOSTA NO CANTO DA ZONA SEGURA (notch, indicador), COM MARGEM
	private func posicionaBotaoSair()
	{
		guard let sair = botaoSair, let safe = viewport?.safeRect else { return }
		let margem = margemHud()
		sair.position.setXY(Double(safe.minX) + margem + Double(sair.frameWidth) * zoomBotaoSair / 2,
		                    Double(safe.minY) + margem + Double(sair.frameHeight) * zoomBotaoSair / 2)
	}

	private func margemHud() -> Double { return 24 }

	//O GOVERNADOR MUDOU O TIER: MENOS FAISCAS NUM APARELHO QUENTE
	override func onQualityChanged(_ settings: SGQualitySettings)
	{
		faiscas.budget = settings.particleBudget
	}

	private func configuraPontos()
	{
		if pontosTemporarios > 0
		{
			pontos += 1
			pontosTemporarios -= 1
		}

		//UM RECORDE NOVO E GRAVADO NA HORA
		if pontos > recorde
		{
			recorde = pontos
			storage?.set(recorde, for: CenaGame.chaveRecorde)
		}

		pontosStr = "\((pontos % 10000) / 1000)"
		pontosStr += "\((pontos % 1000) / 100)"
		pontosStr += "\((pontos % 100) / 10)"
		pontosStr += "\(pontos % 10)"
	}

	//O HUD, EM UNIDADES DE DESIGN E DENTRO DA ZONA SEGURA: BOTAO DE ENCERRAR,
	//VIDAS, PONTOS E A MENSAGEM DE GAME OVER
	override func renderHud(_ renderer: SGRenderer)
	{
		super.renderHud(renderer)

		guard let viewport = viewport else { return }
		let safe = viewport.safeRect
		let margem = margemHud()
		let hud = SGTextStyle(fontSize: corpoHud, color: amarelo, bold: true)

		//A ZONA SEGURA PODE MUDAR (abrir/fechar o aparelho): REPOSICIONA
		posicionaBotaoSair()
		posicionaControles()
		botaoSair?.render(renderer)

		//OS CONTROLES VIRTUAIS SO APARECEM SEM CONTROLE FISICO
		if !(gameManager?.input.capabilities.hasGamepad ?? false)
		{
			stick.render(renderer)
			botaoTiro.render(renderer)
		}

		//AS VIDAS FICAM A DIREITA DO BOTAO DE ENCERRAR, PARA NAO SOBREPOR
		let depoisDoBotao = (botaoSair.map { $0.position.getX() + Double($0.frameWidth) * $0.zoom.getX() / 2 } ?? 0) + margem
		let linha = Double(safe.minY) + margem
		renderer.drawText("VIDAS: \(totalVidas)", at: SGVector2D(depoisDoBotao, linha), style: hud)

		//OS PONTOS FICAM ENCOSTADOS NA BORDA DIREITA DA ZONA SEGURA; O RECORDE
		//LOGO ABAIXO, MENOR
		renderer.drawText(pontosStr, at: SGVector2D(Double(safe.maxX) - margem, linha), style: hud.with(align: .right))
		renderer.drawText(String(format: "RECORDE %04d", recorde), at: SGVector2D(Double(safe.maxX) - margem, linha + corpoHud + 4),
		                  style: hud.with(fontSize: corpoHud * 0.6, align: .right))

		//A DICA DE CONTROLE NO RODAPE DA ZONA SEGURA
		renderer.drawText(dicaDeControle("toque para atirar"), at: SGVector2D(viewport.center.x, Double(safe.maxY) - 36),
		                  style: SGTextStyle.caption.with(color: amarelo, align: .center))

		if gameOver
		{
			renderer.drawText("GAME OVER! - TOQUE PARA REINICIAR", at: viewport.center,
			                  style: hud.with(align: .center))
		}
	}

	private func testaGameOver() -> Bool { return gameOver }

	//O PONTO CAI DENTRO DA CAIXA DO BOTAO DE ENCERRAR?
	private func sobreBotaoSair(_ ponto: SGVector2D) -> Bool
	{
		return botaoSair?.contains(ponto) ?? false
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
				gameManager?.haptics.play(.heavy)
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
		//BROAD PHASE: OS INIMIGOS VISIVEIS ENTRAM NA GRADE; CADA TIRO SO TESTA OS
		//QUE ESTAO NAS MESMAS CELULAS
		grade.clear()
		for inimigo in vetInimigos where inimigo.visible
		{
			grade.insert(inimigo, inimigo.bounds)
		}

		for tiro in vetTiros where tiro.visible
		{
			grade.query(tiro.bounds, into: &candidatos)
			for inimigo in candidatos where inimigo.visible
			{
				if tiro.collide(inimigo)
				{
					boom?.play()
					gameManager?.haptics.play(.light)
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
		for inimigo in vetInimigos
		{
			inimigo.position.setX(inimigo.position.getX() + 20 * inimigo.direction.getX())
			inimigo.position.setY(inimigo.position.getY() + 20 * inimigo.direction.getY())

			//SE JA SAIU DO MUNDO, SETA A VISIBILIDADE DO SPRITE COMO FALSO
			if inimigo.position.getX() < -Double(inimigo.frameWidth) ||
			   inimigo.position.getX() > largura + Double(inimigo.frameWidth) ||
			   inimigo.position.getY() > altura + Double(inimigo.frameHeight)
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
		var referencia: SGSprite?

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

		//AS FAISCAS SAEM DO PONTO DA EXPLOSAO
		faiscas.position = SGVector2D(Double(posX), Double(posY))
		faiscas.snapTransform()
		faiscas.burst(24)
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
		var referencia: SGSprite?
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
		var referencia: SGSprite?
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
			inimigo.position.setX(largura / 2)
			inimigo.position.setY(-Double(inimigo.frameHeight))
			inimigo.direction.setX(0)
			inimigo.direction.setY(1)
		}
		else
		{
			inimigo.position.setX(largura)
			inimigo.position.setY(-Double(inimigo.frameHeight))
			inimigo.direction.setX(-1)
			inimigo.direction.setY(1)
		}
	}

	private func voltaAoMenu()
	{
		//A MUSICA SAI EM FADE (o servico avanca o fade a cada passo)
		musica?.fade(to: 0, duration: 0.6, thenStop: true)
		effect?.stop()
		irParaCena(.menu)
	}

	override func onBack() -> Bool
	{
		voltaAoMenu()
		return true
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

		//DOIS DEDOS CALIBRAM A INCLINACAO (comum as quatro modalidades)
		trataCalibracao()

		//OS CONTROLES VIRTUAIS LEEM OS DEDOS E ESCREVEM NAS ACOES (vale no
		//proximo passo, como qualquer fonte)
		stick.update(touch, engine.input)
		botaoTiro.update(touch, engine.input)

		//DESTACA O BOTAO DE ENCERRAR ENQUANTO O DEDO ESTA SOBRE ELE
		let dedoNoBotao = touch.isTouching() && sobreBotaoSair(touch.getPosition())
		botaoSair?.setCurrentAnimation(dedoNoBotao ? 1 : 0)

		//SOMENTE O TOQUE SOBRE O BOTAO DE ENCERRAR (CANTO SUPERIOR ESQUERDO)
		//OU A ACAO "voltar" (botao B, ESC) VOLTA AO MENU
		let tocouBotaoSair = touch.tapped() && sobreBotaoSair(touch.getTapPosition())

		if tocouBotaoSair
		{
			click?.play()
			voltaAoMenu()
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
		guard let aviao = aviao, let engine = gameManager else
		{
			return
		}

		let touch = engine.touchScreen

		//ATIRA PELA ACAO "fire" (botao virtual, botao A do controle, gatilho) OU
		//TOCANDO A TELA FORA DOS CONTROLES (a cadencia e limitada pelo intervalo
		//do tiro). O DEDO SOBRE O BOTAO DE ENCERRAR NAO ATIRA
		let toqueLivre = touch.isTouching() && !sobreBotaoSair(touch.getPosition())
			&& !stick.isActive && !botaoTiro.contains(touch.getPosition())
		if isDown(.fire) || toqueLivre
		{
			criaTiro(Int(aviao.position.getX()),
			         Int(aviao.position.getY() - Double(aviao.frameHeight) / 2 - 16))
		}

		//MOVE PELAS ACOES: INCLINACAO (SGTilt -> eixos tiltX/tiltY), STICK
		//VIRTUAL, STICK OU DIRECIONAL DO CONTROLE, TUDO PELO MESMO MAPA.
		//A VELOCIDADE MAXIMA E PROPORCIONAL A LARGURA DO MUNDO: O MESMO GESTO
		//ATRAVESSA A MESMA FRACAO DA TELA EM QUALQUER APARELHO
		let velocidadeMaxima = largura * 0.075
		aviao.position.setX(aviao.position.getX() + actions.horizontal(input) * velocidadeMaxima)
		aviao.position.setY(aviao.position.getY() + actions.vertical(input) * velocidadeMaxima)

		//CASO AVIAO SAIA DOS LIMITES DA TELA, RECOLOCA DE VOLTA
		let halfW = Double(aviao.frameWidth) / 2
		let halfH = Double(aviao.frameHeight) / 2

		if aviao.position.getX() < halfW
		{
			aviao.position.setX(halfW)
		}
		else if aviao.position.getX() > largura - halfW
		{
			aviao.position.setX(largura - halfW)
		}

		if aviao.position.getY() < halfH
		{
			aviao.position.setY(halfH)
		}
		else if aviao.position.getY() > altura - halfH
		{
			aviao.position.setY(altura - halfH)
		}
	}
}

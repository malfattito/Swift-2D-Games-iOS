//O botao "voltar ao menu" das modalidades: um retangulo translucido com o
//rotulo, centrado no topo da zona segura e desenhado no HUD (unidades de
//design). Dispara ao TOCAR nele (o tap do UIKit) ou ao pressionar e soltar
//sobre ele (pelo ponteiro do snapshot, sem depender do reconhecedor de
//gesto). As cenas perguntam se o dedo esta nele para nao pular, atirar ou
//acelerar por cima do botao. A acao "voltar" (B, ESC) continua valendo pelo
//onBack de cada cena.

import CoreGraphics
import SGames2D

final class BotaoVoltar: SGNode
{
	var rotulo = "<  MENU"
	let largura = 260.0
	let altura = 72.0
	private let cor = SGColor(argb: 0xFF102030)
	private let borda = SGColor(argb: 0xFFFFFFFF)
	private let estilo = SGTextStyle(fontSize: 34, color: SGColor(argb: 0xFFFFFFFF), bold: true, align: .center)

	//O DEDO ESTA SOBRE O BOTAO NESTE PASSO (destaque e bloqueio do jogo)
	private(set) var pressionado = false
	private var pressaoComecouDentro = false
	private var armado = true

	init()
	{
		super.init(name: "botaoVoltar")
	}

	//A CAIXA DE TOQUE, NO ESPACO DO HUD: O TOPO NA POSICAO, CENTRADO EM X
	var caixa: SGAabb
	{
		return SGAabb(position.x - largura / 2, position.y, position.x + largura / 2, position.y + altura)
	}

	func contains(_ ponto: SGVector2D) -> Bool
	{
		return caixa.contains(ponto)
	}

	//CENTRADO NO TOPO DA ZONA SEGURA (a zona pode mudar: chame a cada quadro)
	func posiciona(_ viewport: SGViewport)
	{
		let safe = viewport.safeRect
		position = SGVector2D(Double(safe.midX), Double(safe.minY) + 12)
	}

	//UM PASSO: DEVOLVE true NO PASSO EM QUE O BOTAO FOI ACIONADO, UMA VEZ SO
	//POR TOQUE (o tap e o soltar do mesmo dedo nao disparam duas vezes)
	func trata(_ engine: SGEngine, _ input: SGInputSnapshot) -> Bool
	{
		let touch = engine.touchScreen
		pressionado = touch.isTouching() && contains(touch.getPosition())

		let ponteiro = input.pointer
		if ponteiro.justPressed { pressaoComecouDentro = contains(ponteiro.position) }
		let soltouDentro = ponteiro.justReleased && pressaoComecouDentro && contains(ponteiro.position)
		if ponteiro.justReleased { pressaoComecouDentro = false }
		let tocou = touch.tapped() && contains(touch.getTapPosition())

		if !armado
		{
			//REARMA QUANDO O TOQUE QUE DISPAROU ACABOU DE VEZ
			armado = !touch.isTouching() && !touch.tapped()
			return false
		}
		guard tocou || soltouDentro else { return false }
		armado = false
		engine.haptics.play(.selection)
		return true
	}

	override func onRender(_ renderer: SGRenderer)
	{
		let r = CGRect(x: -largura / 2, y: 0, width: largura, height: altura)
		renderer.drawRect(r, SGPaint.fill(cor.withAlpha(pressionado ? 0.85 : 0.55)))
		renderer.drawRect(r, SGPaint.stroke(borda.withAlpha(pressionado ? 1 : 0.8), width: 3))
		let alturaDoTexto = renderer.measureText(rotulo, style: estilo).y
		renderer.drawText(rotulo, at: SGVector2D(0, (altura - alturaDoTexto) / 2), style: estilo)
	}
}

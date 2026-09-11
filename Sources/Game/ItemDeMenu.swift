//Um item do menu: um texto focavel, como o MenuItem do example/ do motor Dart.
//Focado, ganha a cor de destaque, cresce um pouco e desenha uma moldura
//translucida atras. A caixa de toque e maior que o texto, para o dedo.

import CoreGraphics
import SGames2D

final class ItemDeMenu: SGNode, SGFocusable
{
	var texto: String
	let largura: Double
	let altura: Double
	let corNormal: SGColor
	let corFoco: SGColor
	private(set) var focado = false

	//O estilo do texto: centrado na posicao do no
	private var estilo: SGTextStyle

	init(_ texto: String, largura: Double = 720, altura: Double = 84,
	     corNormal: SGColor = SGColor(argb: 0xFFE6EDF3), corFoco: SGColor = SGColor(argb: 0xFFFFD447))
	{
		self.texto = texto
		self.largura = largura
		self.altura = altura
		self.corNormal = corNormal
		self.corFoco = corFoco
		estilo = SGTextStyle.menu.with(color: corNormal)
		super.init(name: texto)
	}

	func setFocado(_ valor: Bool)
	{
		focado = valor
		estilo = estilo.with(color: valor ? corFoco : corNormal)
		let escala = valor ? 1.08 : 1.0
		scale = SGVector2D(escala, escala)
	}

	//A caixa de toque, no espaco do pai: o texto comeca em position (topo,
	//centrado) e a caixa o envolve com folga
	var caixa: SGAabb
	{
		let sobra = (altura - estilo.fontSize) / 2
		return SGAabb(position.x - largura / 2, position.y - sobra,
		              position.x + largura / 2, position.y + estilo.fontSize + sobra)
	}

	func contains(_ point: SGVector2D) -> Bool
	{
		return caixa.contains(point)
	}

	override func onRender(_ renderer: SGRenderer)
	{
		if focado
		{
			let local = caixa.translated(-position).rect
			renderer.drawRect(local, SGPaint.fill(corFoco.withAlpha(0.12)))
			renderer.drawRect(local, SGPaint.stroke(corFoco, width: 3))
		}
		renderer.drawText(texto, at: .zero, style: estilo)
	}
}

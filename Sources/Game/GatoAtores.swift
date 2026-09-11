//Os atores da plataforma do gato, portados do cat_player.dart / cat_actors.dart
//do example/ do motor Dart. O SGSprite e final, entao cada ator e uma classe
//que possui o seu sprite (o no na arvore) e a logica por cima dele.

import Foundation
import SGames2D

//As imagens da modalidade (subpasta horizontal) e os quadros do tileset do chao
enum GatoAssets
{
	static let pasta = "horizontal"

	static var gato: URL { return Resources.image("spr_undercat", folder: pasta) }
	static var cachorro: URL { return Resources.image("spr_buldoguewalk", folder: pasta) }
	static var hidrante: URL { return Resources.image("spr_hidro", folder: pasta) }
	static var chao: URL { return Resources.image("spr_solo", folder: pasta) }
	static var agua: URL { return Resources.image("spr_water", folder: pasta) }
	static var ceu: URL { return Resources.image("spr_bkg", folder: pasta) }
	static var placa: URL { return Resources.image("spr_plate", folder: pasta) }
	static var cabeca: URL { return Resources.image("spr_head", folder: pasta) }
	static var peixe: URL { return Resources.image("spr_fish", folder: pasta) }
	static var mapa: URL { return Resources.image("lay_level", "bmp", folder: pasta) }

	static var todas: [URL]
	{
		return [gato, cachorro, hidrante, chao, agua, ceu, placa, cabeca, peixe, mapa]
	}

	//Quadros do tileset do chao (spr_solo: 4 colunas x 2 linhas de 64x64)
	static let gramaEsquerda = 0
	static let gramaMeio = 1
	static let gramaMeioAlt = 2
	static let gramaDireita = 3
	static let terra = 4
	static let terraAlt = 5
	static let plataforma = 6

	//A paleta do lay_level.bmp da modalidade
	static let paleta = [
		SGColorIndex(gramaEsquerda, 0, 255, 0),
		SGColorIndex(gramaMeio, 0, 0, 0),
		SGColorIndex(gramaDireita, 0, 0, 255),
		SGColorIndex(terra, 255, 0, 0),
		SGColorIndex(gramaMeio, 255, 0, 255)
	]

	static let tile = 64.0
}

//O GATO: corpo de plataforma sobre a camada do chao, animacoes por estado,
//dano com recuo e piscada
final class Gato
{
	static let velocidadeCorrida = 330.0
	static let velocidadePulo = 900.0
	static let segundosFerido = 1.5

	let sprite: SGSprite
	let corpo: SGPlatformerBody
	private var tempoFerido = 0.0
	private var olhandoDireita = true
	private var pulando = false

	var ferido: Bool { return tempoFerido > 0 }
	var position: SGVector2D
	{
		get { return sprite.position }
		set { sprite.position = newValue }
	}

	init(_ engine: SGEngine?, chao: SGTileLayer)
	{
		//Folha de 8x8 quadros de 64x128: o pulo e 0-16 (uma vez, o salto
		//inteiro), a espera 16-27, a passada 29-39, o 40 e a queda ao sair de
		//uma borda, 14-15 o dano
		sprite = SGSprite(engine, 8, 8)
		sprite.setSpriteImage(GatoAssets.gato)
		sprite.anchor = SGVector2D(0.5, 1)
		sprite.zIndex = 10
		corpo = SGPlatformerBody(layer: chao, hitbox: SGAabb(-20, -74, 20, 0), gravity: 2400)
		sprite.addBehavior(corpo)

		Gato.adiciona(sprite, "pulo", Array(0 ... 16), fps: 16, loop: false)
		Gato.adiciona(sprite, "espera", Array(16 ... 27), fps: 5, loop: true)
		Gato.adiciona(sprite, "corre", Array(29 ... 39), fps: 16, loop: true)
		Gato.adiciona(sprite, "queda", [40], fps: 1, loop: true)
		Gato.adiciona(sprite, "dano", [14, 15], fps: 8, loop: true)
		sprite.animation.play("espera")
	}

	static func adiciona(_ sprite: SGSprite, _ nome: String, _ quadros: [Int], fps: Int, loop: Bool)
	{
		let animacao = SGAnimation(quadros)
		animacao.setFPS(fps)
		animacao.setLoop(loop)
		sprite.animation.add(animacao, name: nome)
	}

	func dirige(_ direcao: Double)
	{
		corpo.moveHorizontal(direcao * Gato.velocidadeCorrida)
		if direcao > 0 { olhandoDireita = true }
		else if direcao < 0 { olhandoDireita = false }
	}

	@discardableResult
	func pula() -> Bool
	{
		if corpo.jump(Gato.velocidadePulo)
		{
			pulando = true
			sprite.animation.play("pulo", restart: true)
			return true
		}
		return false
	}

	//Soltar o dedo no meio da subida encurta o pulo
	func cortaPulo()
	{
		if corpo.isRising
		{
			corpo.velocity.y *= 0.45
		}
	}

	func fere(pelaDireita: Bool)
	{
		tempoFerido = Gato.segundosFerido
		corpo.velocity = SGVector2D(pelaDireita ? -260 : 260, -520)
		sprite.animation.play("dano", restart: true)
	}

	func renasce(em posicao: SGVector2D)
	{
		sprite.position = posicao
		sprite.snapTransform()
		corpo.halt()
		pulando = false
		tempoFerido = 0
		sprite.opacity = 1
		sprite.animation.play("espera", restart: true)
	}

	//Um passo da logica (o corpo e a animacao andam pela arvore)
	func atualiza(_ dt: TimeInterval)
	{
		sprite.setMirror(!olhandoDireita)
		if tempoFerido > 0
		{
			tempoFerido -= dt
			sprite.opacity = Int((tempoFerido * 12).rounded(.down)) % 2 == 0 ? 1.0 : 0.3
			if tempoFerido <= 0 { sprite.opacity = 1 }
		}
		escolheAnimacao()
	}

	private func escolheAnimacao()
	{
		//Os quadros de dano ficam um instante
		if tempoFerido > Gato.segundosFerido - 0.4 { return }

		if !corpo.isGrounded
		{
			//No ar, o pulo toca a sequencia inteira; sair de uma borda mostra a queda
			sprite.animation.play(pulando ? "pulo" : "queda")
			return
		}
		pulando = false
		sprite.animation.play(abs(corpo.velocity.x) > 1 ? "corre" : "espera")
	}
}

//O CACHORRO: patrulha entre dois x, virando nas pontas
final class Cachorro
{
	let sprite: SGSprite
	let minX: Double
	let maxX: Double
	private var direcao = 1.0
	static let velocidade = 110.0

	init(_ engine: SGEngine?, minX: Double, maxX: Double, position: SGVector2D)
	{
		sprite = SGSprite(engine, 4, 4)
		sprite.setSpriteImage(GatoAssets.cachorro)
		sprite.anchor = SGVector2D(0.5, 1)
		sprite.zIndex = 8
		sprite.position = position
		self.minX = minX
		self.maxX = maxX
		Gato.adiciona(sprite, "anda", Array(0 ... 11), fps: 12, loop: true)
	}

	var caixa: SGAabb { return SGAabb(-26, -74, 26, 0).translated(sprite.position) }

	func atualiza(_ dt: TimeInterval)
	{
		var x = sprite.position.x + direcao * Cachorro.velocidade * dt
		if x > maxX { x = maxX; direcao = -1 }
		else if x < minX { x = minX; direcao = 1 }
		sprite.position.x = x
		sprite.setMirror(direcao < 0)
	}
}

//O HIDRANTE: espera, esguicha por um instante (a caixa do jato fere), repete
final class Hidrante
{
	static let segundosParado = 3.2

	let sprite: SGSprite
	private var restante: Double
	private(set) var esguichando = false

	init(_ engine: SGEngine?, position: SGVector2D, fase: Double = 0)
	{
		//A arte termina 25 px acima do fim do quadro (linha 103 de 128): a
		//ancora fica na base e a posicao do no, no chao
		sprite = SGSprite(engine, 4, 8)
		sprite.setSpriteImage(GatoAssets.hidrante)
		sprite.anchor = SGVector2D(0.5, 103.0 / 128.0)
		sprite.zIndex = 7
		sprite.position = position
		restante = Hidrante.segundosParado + fase
		Gato.adiciona(sprite, "parado", Array(0 ... 15), fps: 8, loop: true)
		Gato.adiciona(sprite, "jato", Array(19 ... 29), fps: 10, loop: false)
		sprite.animation.onComplete = { [weak self] _ in
			self?.esguichando = false
			self?.sprite.animation.play("parado")
		}
	}

	var caixaDoJato: SGAabb { return SGAabb(-46, -100, 44, -28).translated(sprite.position) }

	func atualiza(_ dt: TimeInterval)
	{
		restante -= dt
		if restante <= 0
		{
			esguichando = true
			sprite.animation.play("jato", restart: true)
			restante = Hidrante.segundosParado
		}
	}
}

//O PEIXE: flutua em seno; recolhido, some
final class Peixe
{
	let sprite: SGSprite
	let valor: Int
	private let baseY: Double
	private var tempo = 0.0

	init(_ engine: SGEngine?, position: SGVector2D, valor: Int = 40)
	{
		sprite = SGSprite(engine, 1, 1)
		sprite.setSpriteImage(GatoAssets.peixe)
		sprite.zIndex = 6
		sprite.position = position
		baseY = position.y
		self.valor = valor
	}

	var caixa: SGAabb { return sprite.bounds.inflated(6) }

	func atualiza(_ dt: TimeInterval)
	{
		tempo += dt
		sprite.position.y = baseY + 6 * sin(tempo * 3)
	}
}

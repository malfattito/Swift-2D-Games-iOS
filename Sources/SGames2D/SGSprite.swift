/***********************************************************************
*Name: SGSprite
*Description: represents a visual object
*Author: Silvano Malfatti
*Date: 01/05/20
************************************************************************/

import CoreGraphics
import Foundation

// Um sprite e um NO da arvore de cena (Fase 4): position/zoom/angle sao a
// transformacao do no, o render passa por SGNode (com interpolacao entre
// passos) e onRender desenha o quadro corrente na origem. A API herdada do
// JGames2D (position, zoom, angle, vetAnim...) continua valendo.
public final class SGSprite: SGNode, SGFocusable
{
	//Class attributes
	private var mirror: Bool = false
	private let countLines: Int
	private let countColumns: Int

	public var speed = SGVector2D()
	public var direction = SGVector2D()
	public var spriteImage: SGImage?
	public let animation = SGAnimationController()
	public weak var gameManager: SGEngine?
	public var autoRender = false

	//Ancora do quadro em fracao (0.5, 0.5 = centro, como o JGSprite)
	public var anchor = SGVector2D.half
	public var opacity = 1.0
	//Multiplica a cor da arte; nil desenha como ela e
	public var tint: SGColor?

	//Quadro fixo, usado quando o sprite nao tem animacoes
	public var frame = 0

	//API herdada: zoom e a escala do no, angle a rotacao
	public var zoom: SGVector2D
	{
		get { return scale }
		set { scale = newValue }
	}

	public var angle: CGFloat
	{
		get { return CGFloat(rotation) }
		set { rotation = Double(newValue) }
	}

	public var vetAnim: [SGAnimation] { return animation.animations }

	//Movimento temporizado (moveTo): interpola da posicao inicial ate a final
	private let moveTimer = SGTimer(0)
	private var initMove = SGVector2D()
	private var endMove = SGVector2D()

	public var imageWidth = 0
	public var imageHeight = 0
	public var frameWidth = 0
	public var frameHeight = 0

	/***********************************************************
	*Name: SGSprite
	*Description: constructor
	*Parameters: SGEngine, Int, Int
	*Return: None
	************************************************************/
	public init(_ manager: SGEngine?, _ lines: Int, _ columns: Int)
	{
		countLines = lines
		countColumns = columns
		gameManager = manager
		super.init()
	}

	//Um sprite a partir de uma folha ja carregada (testes, atlas)
	public convenience init(image: SGImage, lines: Int = 1, columns: Int = 1)
	{
		self.init(nil, lines, columns)
		setSpriteImage(image)
	}

	/***********************************************************
	*Name: setSpriteImage
	*Description: set the sprite reference image and slice it into a
	*             lines x columns grid of frames
	*Parameters: URL
	*Return: none
	************************************************************/
	public func setSpriteImage(_ url: URL)
	{
		guard countLines > 0, countColumns > 0 else
		{
			SGLog.error("SGSprite: numero de linhas e colunas deve ser maior que zero (\(countLines)x\(countColumns))")
			return
		}

		//Imagem ausente vira um xadrez magenta do tamanho de uma grade de
		//quadros de 32 px: o erro aparece na tela e no log, e o jogo segue
		setSpriteImage(SGImageManager.loadImageOrPlaceholder(url, width: 32 * countColumns, height: 32 * countLines))
	}

	public func setSpriteImage(_ image: SGImage)
	{
		guard countLines > 0, countColumns > 0 else { return }
		spriteImage = image
		imageWidth = image.imageWidth
		imageHeight = image.imageHeight
		frameWidth = imageWidth / countColumns
		frameHeight = imageHeight / countLines
	}

	public var frameCount: Int { return countLines * countColumns }

	//Retangulo do quadro na folha de sprites (o renderer recorta e cacheia)
	public func frameRect(_ index: Int) -> CGRect
	{
		let i = min(max(0, index), max(0, frameCount - 1))
		return CGRect(x: (i % countColumns) * frameWidth, y: (i / countColumns) * frameHeight,
		              width: frameWidth, height: frameHeight)
	}

	public func setMirror(_ mirror: Bool) { self.mirror = mirror }
	public func getMirror() -> Bool { return mirror }
	public var flipX: Bool { get { return mirror } set { mirror = newValue } }
	public var flipY = false

	/***********************************************************
	*Name: addAnimation
	*Description: creates and adds a new animation from an explicit list of
	*             frames
	*Parameters: Int, Bool, Int...
	*Return: none
	************************************************************/
	public func addAnimation(_ fps: Int, _ repeatLoop: Bool, _ frames: Int...)
	{
		addAnimation(fps, repeatLoop, frames)
	}

	/***********************************************************
	*Name: addAnimation
	*Description: creates and adds a new animation from a contiguous range
	*Parameters: Int, Bool, Int, Int
	*Return: none
	************************************************************/
	public func addAnimationRange(_ fps: Int, _ repeatLoop: Bool, _ initFrame: Int, _ endFrame: Int)
	{
		if endFrame <= initFrame
		{
			return
		}

		addAnimation(fps, repeatLoop, Array(initFrame ... endFrame))
	}

	private func addAnimation(_ fps: Int, _ repeatLoop: Bool, _ frames: [Int])
	{
		guard !frames.isEmpty else
		{
			SGLog.warning("SGSprite: animacao sem quadros ignorada")
			return
		}

		let sequence = SGAnimation(frames)
		sequence.setLoop(repeatLoop)
		sequence.setFPS(fps)
		animation.add(sequence)
	}

	/***********************************************************
	*Name: setCurrentAnimation
	*Description: selects the current animation by index
	*Parameters: Int
	*Return: none
	************************************************************/
	public func setCurrentAnimation(_ index: Int)
	{
		animation.play(index)
	}

	public func getCurrentAnimationIndex() -> Int { return animation.current }

	public func getCurrentAnimation() -> SGAnimation?
	{
		return animation.currentAnimation
	}

	public func restartAnimation()
	{
		animation.restart()
	}

	//Compatibilidade: um passo do sprite fora da arvore (SGLevel.update)
	public func updateSprite()
	{
		update(SGTimeManager.getDeltaTime())
	}

	public override func onUpdate(_ dt: TimeInterval)
	{
		updateMove()
		animation.update()
	}

	/***********************************************************
	*Name: isMoveEnded
	*Description: tells if a timed move has finished
	*Parameters: none
	*Return: Bool
	************************************************************/
	public func isMoveEnded() -> Bool
	{
		return moveTimer.getEndTime() <= 0
	}

	/***********************************************************
	*Name: moveTo
	*Description: starts moving the sprite to a new position over a time
	*             interval, in milliseconds
	*Parameters: Int64, SGVector2D
	*Return: none
	************************************************************/
	public func moveTo(_ timer: Int64, _ newPosition: SGVector2D)
	{
		initMove.setXY(position.getX(), position.getY())

		//Copia os valores: guardar a referencia faria o sprite compartilhar o
		//vetor de quem chamou (aqui, por SGVector2D ser struct, ja e copia)
		endMove.setXY(newPosition.getX(), newPosition.getY())

		let samePosition = (initMove.getX() == endMove.getX()) && (initMove.getY() == endMove.getY())

		if timer <= 0 || samePosition
		{
			position.setXY(endMove.getX(), endMove.getY())
			moveTimer.restart(0)
		}
		else
		{
			moveTimer.restart(timer)
		}
	}

	/***********************************************************
	*Name: updateMove
	*Description: advances the timed move by the frame time
	*Parameters: none
	*Return: none
	************************************************************/
	private func updateMove()
	{
		moveTimer.update()

		if moveTimer.getEndTime() == 0
		{
			return
		}

		if moveTimer.isTimeEnded()
		{
			position.setXY(endMove.getX(), endMove.getY())
			moveTimer.restart(0)
			return
		}

		//Interpolacao linear entre a posicao inicial e a final
		let progress = Double(moveTimer.getCurrentTime()) / Double(moveTimer.getEndTime())

		position.setXY(initMove.getX() + (endMove.getX() - initMove.getX()) * progress,
		               initMove.getY() + (endMove.getY() - initMove.getY()) * progress)
	}

	/***********************************************************
	*Name: render
	*Description: render the sprite into the back buffer
	*Parameters: none / SGVector2D
	*Return: none
	************************************************************/
	//Desenha o quadro corrente na origem do no (a transformacao ja foi
	//empilhada por SGNode.render, interpolada entre passos)
	public override func onRender(_ renderer: SGRenderer)
	{
		guard let image = spriteImage, frameCount > 0 else
		{
			return
		}

		renderer.drawImage(image, source: frameRect(getRenderFrameIndex()), position: .zero,
		                   anchor: anchor, scale: .one, rotation: 0,
		                   flipX: mirror, flipY: flipY, opacity: opacity, tint: tint)
	}

	//Sem filhos, o sprite e uma unica chamada de desenho com a sua
	//transformacao (posicao, escala e rotacao vao na propria chamada)
	public override func onRenderLeaf(_ renderer: SGRenderer, _ transform: SGTransform2D) -> Bool
	{
		guard let image = spriteImage, frameCount > 0 else { return true }

		renderer.drawImage(image, source: frameRect(getRenderFrameIndex()), position: transform.position,
		                   anchor: anchor, scale: transform.scale, rotation: transform.rotation,
		                   flipX: mirror, flipY: flipY, opacity: opacity, tint: tint)
		return true
	}

	private func getRenderFrameIndex() -> Int
	{
		let frameIndex = animation.count > 0 ? animation.frame : frame
		return (frameIndex >= 0 && frameIndex < frameCount) ? frameIndex : 0
	}

	/***********************************************************
	*Name: contains
	*Description: is the point inside the sprite's box? Centre at position,
	*             half extents from the frame size times the zoom. This is the
	*             hit test the menu and the in-game exit button use for touch.
	*Parameters: SGVector2D
	*Return: Bool
	************************************************************/
	//A caixa do sprite no espaco do pai (centro em position, meia-extensao
	//pelo quadro vezes a escala)
	public var bounds: SGAabb
	{
		return SGAabb(center: position, width: abs(Double(frameWidth) * zoom.x), height: abs(Double(frameHeight) * zoom.y))
	}

	public func contains(_ point: SGVector2D) -> Bool
	{
		let halfWidth = abs(Double(frameWidth) * zoom.x) / 2.0
		let halfHeight = abs(Double(frameHeight) * zoom.y) / 2.0

		return abs(point.x - position.x) < halfWidth &&
		       abs(point.y - position.y) < halfHeight
	}

	public func collide(_ sprite: SGSprite?) -> Bool
	{
		guard let sprite = sprite else
		{
			return false
		}

		let halfWidth = abs(Double(frameWidth) * zoom.x) / 2.0
		let halfHeight = abs(Double(frameHeight) * zoom.y) / 2.0
		let otherHalfWidth = abs(Double(sprite.frameWidth) * sprite.zoom.x) / 2.0
		let otherHalfHeight = abs(Double(sprite.frameHeight) * sprite.zoom.y) / 2.0

		return abs(position.x - sprite.position.x) < (halfWidth + otherHalfWidth) &&
		       abs(position.y - sprite.position.y) < (halfHeight + otherHalfHeight)
	}

	//Circulos em volta dos quadros: a maior meia-medida de cada um
	public func collideCircle(_ sprite: SGSprite) -> Bool
	{
		let mine = bounds
		let theirs = sprite.bounds
		let reach = (max(mine.width, mine.height) + max(theirs.width, theirs.height)) / 2
		let d = position - sprite.position
		return d.dot(d) < reach * reach
	}

	//O quadro girado com o sprite, para colidir sem o ar dos cantos
	public var orientedBounds: SGObb
	{
		return SGObb(bounds, rotation: rotation)
	}

	/***********************************************************
	*Name: collides
	*Description: a caixa do sprite toca uma celula preenchida da camada?
	*             Os dois precisam ter o mesmo pai. `box` troca a caixa do
	*             quadro quando a arte e menor que ele; `isSolid` diz quais
	*             quadros da folha contam.
	*Parameters: SGTileLayer, SGAabb?, ((Int) -> Bool)?
	*Return: Bool
	************************************************************/
	public func collides(with layer: SGTileLayer, box: SGAabb? = nil, isSolid: ((Int) -> Bool)? = nil) -> Bool
	{
		return layer.overlapsBox((box ?? bounds).translated(-layer.position), isSolid: isSolid)
	}
}

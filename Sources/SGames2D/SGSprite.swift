/***********************************************************************
*Name: SGSprite
*Description: represents a visual object
*Author: Silvano Malfatti
*Date: 01/05/20
************************************************************************/

import CoreGraphics
import Foundation

public final class SGSprite
{
	//Class attributes
	private var currentAnimation: Int = -1
	private var mirror: Bool = false
	private let countLines: Int
	private let countColumns: Int

	public var speed = SGVector2D()
	public var position = SGVector2D()
	public var direction = SGVector2D()
	public var zoom = SGVector2D(1, 1)
	public var spriteImage: SGImage?
	public var vetAnim: [SGAnimation] = []
	public weak var gameManager: SGEngine?
	public var visible = true
	public var autoRender = false

	//Movimento temporizado (moveTo): interpola da posicao inicial ate a final
	private let moveTimer = SGTimer(0)
	private var initMove = SGVector2D()
	private var endMove = SGVector2D()

	public var imageWidth = 0
	public var imageHeight = 0
	public var frameWidth = 0
	public var frameHeight = 0
	public var angle: CGFloat = 0.0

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
		let image = SGImageManager.loadImageOrPlaceholder(url, width: 32 * countColumns, height: 32 * countLines)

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

		let animation = SGAnimation(frames)
		animation.setLoop(repeatLoop)
		animation.setFPS(fps)

		vetAnim.append(animation)

		if vetAnim.count == 1
		{
			currentAnimation = 0
		}
	}

	/***********************************************************
	*Name: setCurrentAnimation
	*Description: selects the current animation by index
	*Parameters: Int
	*Return: none
	************************************************************/
	public func setCurrentAnimation(_ index: Int)
	{
		if index < 0 || index > vetAnim.count - 1
		{
			return
		}

		if index != currentAnimation
		{
			currentAnimation = index
			restartAnimation()
		}
	}

	public func getCurrentAnimationIndex() -> Int { return currentAnimation }

	public func getCurrentAnimation() -> SGAnimation?
	{
		if currentAnimation < 0 || currentAnimation >= vetAnim.count
		{
			return nil
		}

		return vetAnim[currentAnimation]
	}

	public func restartAnimation()
	{
		if currentAnimation >= 0 && currentAnimation < vetAnim.count
		{
			vetAnim[currentAnimation].restart()
		}
	}

	/***********************************************************
	*Name: updateSprite
	*Description: updates the sprite states
	*Parameters: none
	*Return: none
	************************************************************/
	public func updateSprite()
	{
		updateMove()

		if currentAnimation >= 0 && currentAnimation < vetAnim.count
		{
			vetAnim[currentAnimation].update()
		}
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
	public func render(_ renderer: SGRenderer)
	{
		render(renderer, at: position)
	}

	//Desenha o quadro corrente ancorado no centro de `position`: espelho e
	//zoom pela escala, rotacao pelo angulo. O renderer faz o culling.
	public func render(_ renderer: SGRenderer, at position: SGVector2D)
	{
		guard visible, let image = spriteImage, frameCount > 0 else
		{
			return
		}

		renderer.drawImage(image, source: frameRect(getRenderFrameIndex()), position: position,
		                   anchor: .half, scale: zoom, rotation: Double(angle),
		                   flipX: mirror, flipY: false, opacity: 1)
	}

	private func getRenderFrameIndex() -> Int
	{
		if vetAnim.isEmpty || currentAnimation < 0
		{
			return 0
		}

		let frameIndex = vetAnim[currentAnimation].getCurrentFrameIndex()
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
}

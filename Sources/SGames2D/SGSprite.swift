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
	private var vetQuads: [CGImage] = []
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

		//Pre-recorta cada quadro, como o JGSprite fazia com BufferedImages
		vetQuads = []
		for index in 0 ..< (countLines * countColumns)
		{
			let fx = (index % countColumns) * frameWidth
			let fy = (index / countColumns) * frameHeight
			let rect = CGRect(x: fx, y: fy, width: frameWidth, height: frameHeight)

			if let quad = image.frame(rect)
			{
				//Pre-invertido para o back buffer y-down: render desenha sem flip local
				vetQuads.append(SGImage.flippedVertically(quad))
			}
		}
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
	public func render()
	{
		render(position)
	}

	public func render(_ position: SGVector2D)
	{
		guard visible, !vetQuads.isEmpty,
		      let engine = gameManager,
		      let g = engine.windowManager?.context
		else
		{
			return
		}

		//Nao adianta enviar para o Core Graphics o que cai fora da tela
		if isOffScreen(position)
		{
			return
		}

		let quad = vetQuads[getRenderFrameIndex()]
		let fw = CGFloat(frameWidth)
		let fh = CGFloat(frameHeight)

		g.saveGState()
		//O contexto esta em y-para-baixo (origem no topo, como o Java2D). Monta
		//a mesma transformacao do JGSprite: centro na posicao, rotaciona,
		//escala (espelha) e translada meio quadro para a origem ficar no canto
		//superior esquerdo da imagem.
		g.translateBy(x: CGFloat(position.x), y: CGFloat(position.y))
		g.rotate(by: angle)
		g.scaleBy(x: mirror ? -CGFloat(zoom.x) : CGFloat(zoom.x), y: CGFloat(zoom.y))
		g.translateBy(x: -fw / 2.0, y: -fh / 2.0)

		//O quadro ja e pre-invertido no fatiamento, entao um unico draw o poe em
		//pe no contexto y-down, sem o flip local que havia aqui
		g.draw(quad, in: CGRect(x: 0, y: 0, width: fw, height: fh))

		g.restoreGState()
	}

	/***********************************************************
	*Name: isOffScreen
	*Description: tells if the sprite falls completely outside the drawing area
	*Parameters: SGVector2D
	*Return: Bool
	************************************************************/
	private func isOffScreen(_ position: SGVector2D) -> Bool
	{
		guard let window = gameManager?.windowManager else
		{
			return false
		}

		var halfWidth = abs(Double(frameWidth) * zoom.x) / 2.0
		var halfHeight = abs(Double(frameHeight) * zoom.y) / 2.0

		//Girado, o sprite ocupa ate a propria diagonal em cada eixo
		if angle != 0.0
		{
			let radius = (halfWidth * halfWidth + halfHeight * halfHeight).squareRoot()
			halfWidth = radius
			halfHeight = radius
		}

		return (position.x + halfWidth < 0) ||
		       (position.y + halfHeight < 0) ||
		       (position.x - halfWidth > Double(window.getResolutionWidth())) ||
		       (position.y - halfHeight > Double(window.getResolutionHeight()))
	}

	private func getRenderFrameIndex() -> Int
	{
		if vetAnim.isEmpty || currentAnimation < 0
		{
			return 0
		}

		let frameIndex = vetAnim[currentAnimation].getCurrentFrameIndex()

		return (frameIndex >= 0 && frameIndex < vetQuads.count) ? frameIndex : 0
	}

	/***********************************************************
	*Name: collide
	*Description: axis-aligned box overlap test, done directly on the
	*             coordinates to avoid allocating a rectangle per pair
	*Parameters: SGSprite
	*Return: Bool
	************************************************************/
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

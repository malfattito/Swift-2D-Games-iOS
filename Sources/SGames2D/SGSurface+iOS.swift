/***********************************************************************
*Name: SGSurfaceView (iOS)
*Description: the iOS render surface. Hosts the finished frame in a CALayer the
*             compositor scales (GPU), letterboxing to the screen with nearest
*             filtering (sharp pixel art). Touches feed the SGInputManager as the
*             engine's "mouse": position + press/release, mapped into back buffer
*             coordinates - which drives the menu's aim/click directly.
*Author: Silvano Malfatti
************************************************************************/

#if os(iOS)
import UIKit
import QuartzCore

public final class SGSurfaceView: UIView, SGRenderSurface
{
	public weak var inputManager: SGInputManager?

	private let gameWidth: Int
	private let gameHeight: Int

	//Camada dedicada ao quadro do jogo. O fundo preto da propria view faz o
	//letterbox; a camada mostra o CGImage esticado ate a caixa aspect-fit.
	private let displayLayer = CALayer()

	public init(frame: CGRect, gameWidth: Int, gameHeight: Int)
	{
		self.gameWidth = gameWidth
		self.gameHeight = gameHeight
		super.init(frame: frame)

		backgroundColor = .black
		isMultipleTouchEnabled = false
		isUserInteractionEnabled = true

		displayLayer.magnificationFilter = .nearest
		displayLayer.minificationFilter = .nearest
		displayLayer.contentsGravity = .resize
		displayLayer.contentsScale = 1.0
		layer.addSublayer(displayLayer)
	}

	@available(*, unavailable)
	public required init?(coder: NSCoder)
	{
		fatalError("SGSurfaceView: init(coder:) nao suportado")
	}

	public override func layoutSubviews()
	{
		super.layoutSubviews()
		//Sem animacao implicita ao reposicionar a camada (rotacao/resize)
		CATransaction.begin()
		CATransaction.setDisableActions(true)
		displayLayer.frame = contentRect()
		CATransaction.commit()
	}

	// ---- exibicao -----------------------------------------------------------

	public func present(_ image: CGImage)
	{
		CATransaction.begin()
		CATransaction.setDisableActions(true)
		displayLayer.contents = image
		CATransaction.commit()
	}

	/***********************************************************
	*Name: contentRect
	*Description: the largest rectangle that fits the view keeping the game aspect
	*             ratio (aspect-fit); the frame is drawn here and the rest is the
	*             black letterbox
	************************************************************/
	private func contentRect() -> CGRect
	{
		guard gameWidth > 0, gameHeight > 0 else { return bounds }

		let resW = CGFloat(gameWidth)
		let resH = CGFloat(gameHeight)
		let scale = min(bounds.width / resW, bounds.height / resH)
		let w = resW * scale
		let h = resH * scale

		return CGRect(x: (bounds.width - w) / 2, y: (bounds.height - h) / 2, width: w, height: h)
	}

	/***********************************************************
	*Name: toBackBuffer
	*Description: converts a touch point into back buffer coordinates, undoing the
	*             letterbox offset and scale so the touch lands where the game sees
	************************************************************/
	private func toBackBuffer(_ point: CGPoint) -> CGPoint
	{
		let rect = contentRect()
		guard rect.width > 0, rect.height > 0 else { return point }

		let scaleX = CGFloat(gameWidth) / rect.width
		let scaleY = CGFloat(gameHeight) / rect.height
		return CGPoint(x: (point.x - rect.minX) * scaleX, y: (point.y - rect.minY) * scaleY)
	}

	// ---- toque como "mouse" do motor ----------------------------------------

	private func forwardPosition(_ touches: Set<UITouch>)
	{
		guard let touch = touches.first else { return }
		let point = toBackBuffer(touch.location(in: self))
		inputManager?.onMouseMoved(Double(point.x), Double(point.y))
	}

	public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?)
	{
		forwardPosition(touches)
		inputManager?.onMouseDown()
	}

	public override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?)
	{
		forwardPosition(touches)
	}

	public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?)
	{
		forwardPosition(touches)
		inputManager?.onMouseUp()
	}

	public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?)
	{
		inputManager?.onMouseUp()
	}
}
#endif

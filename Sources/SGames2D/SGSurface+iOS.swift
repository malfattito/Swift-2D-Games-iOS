/***********************************************************************
*Name: SGSurfaceView (iOS)
*Description: the iOS render surface. Hosts the finished frame in a CALayer the
*             compositor scales (GPU), letterboxing with nearest filtering (sharp
*             pixel art). Recognises the touch gestures (UIKit) and feeds them to
*             the engine's SGTouchScreen in back buffer coordinates: raw position
*             and finger-down state, plus tap, two-finger tap, long press, drag
*             and pinch.
*Author: Silvano Malfatti
************************************************************************/

#if os(iOS)
import UIKit
import QuartzCore

public final class SGSurfaceView: UIView, SGRenderSurface, UIGestureRecognizerDelegate
{
	public weak var touchScreen: SGTouchScreen?

	private let gameWidth: Int
	private let gameHeight: Int
	private let displayLayer = CALayer()

	public init(frame: CGRect, gameWidth: Int, gameHeight: Int)
	{
		self.gameWidth = gameWidth
		self.gameHeight = gameHeight
		super.init(frame: frame)

		backgroundColor = .black
		isMultipleTouchEnabled = true
		isUserInteractionEnabled = true

		displayLayer.magnificationFilter = .nearest
		displayLayer.minificationFilter = .nearest
		displayLayer.contentsGravity = .resize
		displayLayer.contentsScale = 1.0
		layer.addSublayer(displayLayer)

		setupGestures()
	}

	@available(*, unavailable)
	public required init?(coder: NSCoder)
	{
		fatalError("SGSurfaceView: init(coder:) nao suportado")
	}

	public override func layoutSubviews()
	{
		super.layoutSubviews()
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

	// ---- geometria ----------------------------------------------------------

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

	private func toBackBuffer(_ point: CGPoint) -> CGPoint
	{
		let rect = contentRect()
		guard rect.width > 0, rect.height > 0 else { return point }

		let scaleX = CGFloat(gameWidth) / rect.width
		let scaleY = CGFloat(gameHeight) / rect.height
		return CGPoint(x: (point.x - rect.minX) * scaleX, y: (point.y - rect.minY) * scaleY)
	}

	//Fator de conversao de um deslocamento (view -> back buffer), uniforme nos
	//dois eixos porque a escala do letterbox preserva a proporcao
	private func backBufferScale() -> CGFloat
	{
		let rect = contentRect()
		return rect.width > 0 ? CGFloat(gameWidth) / rect.width : 1
	}

	// ---- gestos -------------------------------------------------------------

	private func setupGestures()
	{
		let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
		tap.cancelsTouchesInView = false
		tap.delaysTouchesEnded = false

		let twoFinger = UITapGestureRecognizer(target: self, action: #selector(handleTwoFingerTap(_:)))
		twoFinger.numberOfTouchesRequired = 2
		twoFinger.cancelsTouchesInView = false

		let longPress = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress(_:)))
		longPress.cancelsTouchesInView = false

		let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
		pan.cancelsTouchesInView = false

		let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
		pinch.cancelsTouchesInView = false

		for recognizer in [tap, twoFinger, longPress, pan, pinch] as [UIGestureRecognizer]
		{
			recognizer.delegate = self
			addGestureRecognizer(recognizer)
		}
	}

	//Deixa os gestos coexistirem (ex.: segurar para atirar + reconhecer o resto)
	public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
	                              shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool
	{
		return true
	}

	@objc private func handleTap(_ g: UITapGestureRecognizer)
	{
		let p = toBackBuffer(g.location(in: self))
		touchScreen?.onTap(Double(p.x), Double(p.y))
	}

	@objc private func handleTwoFingerTap(_ g: UITapGestureRecognizer)
	{
		touchScreen?.onTwoFingerTap()
	}

	@objc private func handleLongPress(_ g: UILongPressGestureRecognizer)
	{
		guard g.state == .began else { return }
		let p = toBackBuffer(g.location(in: self))
		touchScreen?.onLongPress(Double(p.x), Double(p.y))
	}

	@objc private func handlePan(_ g: UIPanGestureRecognizer)
	{
		let p = toBackBuffer(g.location(in: self))
		let t = g.translation(in: self)
		let scale = backBufferScale()
		g.setTranslation(.zero, in: self)   //delta incremental por chamada

		let active = (g.state == .began || g.state == .changed)
		touchScreen?.onDrag(Double(p.x), Double(p.y),
		                    Double(t.x * scale), Double(t.y * scale), active: active)
	}

	@objc private func handlePinch(_ g: UIPinchGestureRecognizer)
	{
		guard g.state == .changed else { return }
		touchScreen?.onPinch(Double(g.scale))
		g.scale = 1   //fator incremental por chamada
	}

	// ---- toque cru: posicao + dedo pressionado ------------------------------

	private func forwardPosition(_ touches: Set<UITouch>)
	{
		guard let touch = touches.first else { return }
		let p = toBackBuffer(touch.location(in: self))
		touchScreen?.onTouchMoved(Double(p.x), Double(p.y))
	}

	public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?)
	{
		guard let touch = touches.first else { return }
		let p = toBackBuffer(touch.location(in: self))
		touchScreen?.onTouchDown(Double(p.x), Double(p.y))
	}

	public override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?)
	{
		forwardPosition(touches)
	}

	public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?)
	{
		//So solta quando nao ha mais dedos na tela
		if event?.allTouches?.contains(where: { $0.phase != .ended && $0.phase != .cancelled }) != true
		{
			touchScreen?.onTouchUp()
		}
	}

	public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?)
	{
		touchScreen?.onTouchUp()
	}
}
#endif

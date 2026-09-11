/***********************************************************************
*Name: SGSurfaceView (iOS)
*Description: the iOS render surface. There is NO fixed game resolution here:
*             the back buffer is always the whole screen. The view reports its
*             own size (in points) through onResize and the engine rebuilds the
*             back buffer to match, so the frame fills the view edge to edge -
*             no letterbox, no black bars, nothing cropped. The finished frame
*             lives in a CALayer the compositor scales to the device pixels with
*             nearest filtering (sharp pixel art). The view also recognises the
*             touch gestures (UIKit) and feeds them to the engine's
*             SGTouchScreen: raw position and finger-down state, plus tap,
*             two-finger tap, long press, drag and pinch. Because the back
*             buffer matches the view, touch coordinates need no conversion.
*Author: Silvano Malfatti
************************************************************************/

#if os(iOS) || os(tvOS)
import Metal
import QuartzCore
import SGames2D
import UIKit

public final class SGSurfaceView: UIView, SGRenderSurface, UIGestureRecognizerDelegate
{
	public weak var touchScreen: SGTouchScreen?

	//O viewport do motor: converte os pontos da tela em unidades de design
	//antes de escrever na SGTouchScreen (sem ele, a conversao e identidade)
	public weak var viewport: SGViewport?

	//Avisa o tamanho da area de desenho (em pontos) a cada layout. O host liga
	//isto ao windowManager, que refaz o back buffer no tamanho da tela.
	public var onResize: ((Int, Int) -> Void)?

	//Avisa a area segura do aparelho (notch, indicador, dobradica), em pontos
	public var onSafeAreaChange: ((SGEdgeInsets) -> Void)?
	private var lastReportedInsets = SGEdgeInsets(top: -1)

	private let displayLayer = CALayer()
	private var lastReportedSize = CGSize.zero

	//Com o backend Metal, o quadro vai direto para esta camada (a CALayer do
	//back buffer da CPU fica escondida)
	public private(set) var metalLayer: CAMetalLayer?

	//Ids estaveis por UITouch, para o multitoque da SGTouchScreen
	private var touchIds: [ObjectIdentifier: Int] = [:]
	private var nextTouchId = 1

	public override init(frame: CGRect)
	{
		super.init(frame: frame)

		backgroundColor = .black
		#if os(iOS)
		isMultipleTouchEnabled = true
		#endif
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

	//Tamanho do back buffer: a area de desenho inteira, em pontos. Em pontos (e
	//nao em pixels de tela) porque o back buffer e desenhado na CPU; a camada
	//amplia ate a resolucao nativa na GPU, mantendo o visual de pixel art.
	public var backBufferSize: (width: Int, height: Int)
	{
		return (max(1, Int(bounds.width.rounded())), max(1, Int(bounds.height.rounded())))
	}

	/***********************************************************
	*Name: enableMetal
	*Description: adds a CAMetalLayer over the whole view for the GPU
	*             renderer; the drawable follows the view size in device
	*             pixels. Returns nil when Metal is not available.
	*Parameters: MTLDevice
	*Return: CAMetalLayer?
	************************************************************/
	@discardableResult
	public func enableMetal(device: MTLDevice) -> CAMetalLayer?
	{
		if let existing = metalLayer { return existing }
		let metal = CAMetalLayer()
		metal.device = device
		metal.pixelFormat = .bgra8Unorm
		metal.framebufferOnly = true
		metal.contentsScale = window?.screen.scale ?? UIScreen.main.scale
		metal.frame = bounds
		metal.drawableSize = CGSize(width: bounds.width * metal.contentsScale, height: bounds.height * metal.contentsScale)
		layer.addSublayer(metal)
		displayLayer.isHidden = true
		metalLayer = metal
		return metal
	}

	public override func layoutSubviews()
	{
		super.layoutSubviews()

		CATransaction.begin()
		CATransaction.setDisableActions(true)
		displayLayer.frame = bounds   //o quadro ocupa a tela inteira
		if let metal = metalLayer
		{
			metal.frame = bounds
			metal.drawableSize = CGSize(width: bounds.width * metal.contentsScale, height: bounds.height * metal.contentsScale)
		}
		CATransaction.commit()

		//So avisa quando o tamanho muda de fato (layout roda varias vezes)
		if bounds.size != lastReportedSize
		{
			lastReportedSize = bounds.size
			let size = backBufferSize
			onResize?(size.width, size.height)
		}

		reportSafeArea()
	}

	public override func safeAreaInsetsDidChange()
	{
		super.safeAreaInsetsDidChange()
		reportSafeArea()
	}

	private func reportSafeArea()
	{
		let i = safeAreaInsets
		let insets = SGEdgeInsets(top: Double(i.top), left: Double(i.left), bottom: Double(i.bottom), right: Double(i.right))
		if insets != lastReportedInsets
		{
			lastReportedInsets = insets
			onSafeAreaChange?(insets)
		}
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

	//Ponto da view (tela, em pontos) -> unidades de design, desfazendo a escala
	//e o deslocamento do viewport (letterbox)
	private func toBackBuffer(_ point: CGPoint) -> CGPoint
	{
		guard let viewport = viewport else { return point }
		return viewport.screenToDesign(SGVector2D(point)).cgPoint
	}

	//Deslocamento da tela -> deslocamento no design (so a escala)
	private func toDesignDelta(_ delta: CGPoint) -> CGPoint
	{
		guard let viewport = viewport else { return delta }
		return CGPoint(x: delta.x / CGFloat(viewport.scaleX), y: delta.y / CGFloat(viewport.scaleY))
	}

	// ---- gestos -------------------------------------------------------------

	private func setupGestures()
	{
		let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
		tap.cancelsTouchesInView = false
		tap.delaysTouchesEnded = false

		let twoFinger = UITapGestureRecognizer(target: self, action: #selector(handleTwoFingerTap(_:)))
		#if os(iOS)
		twoFinger.numberOfTouchesRequired = 2
		#endif
		twoFinger.cancelsTouchesInView = false

		let longPress = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress(_:)))
		longPress.cancelsTouchesInView = false

		let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
		pan.cancelsTouchesInView = false

		var recognizers: [UIGestureRecognizer] = [tap, twoFinger, longPress, pan]
		#if os(iOS)
		let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
		pinch.cancelsTouchesInView = false
		recognizers.append(pinch)
		#endif

		for recognizer in recognizers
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
		let t = toDesignDelta(g.translation(in: self))
		g.setTranslation(.zero, in: self)   //delta incremental por chamada

		let active = (g.state == .began || g.state == .changed)
		touchScreen?.onDrag(Double(p.x), Double(p.y),
		                    Double(t.x), Double(t.y), active: active)
	}

	#if os(iOS)
	@objc private func handlePinch(_ g: UIPinchGestureRecognizer)
	{
		guard g.state == .changed else { return }
		touchScreen?.onPinch(Double(g.scale))
		g.scale = 1   //fator incremental por chamada
	}
	#endif

	// ---- toque cru: posicao + dedo pressionado, e cada dedo por id ----------

	private func id(for touch: UITouch) -> Int
	{
		let key = ObjectIdentifier(touch)
		if let id = touchIds[key] { return id }
		let id = nextTouchId
		nextTouchId += 1
		touchIds[key] = id
		return id
	}

	private func forwardPosition(_ touches: Set<UITouch>)
	{
		guard let touch = touches.first else { return }
		let p = toBackBuffer(touch.location(in: self))
		touchScreen?.onTouchMoved(Double(p.x), Double(p.y))
	}

	public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?)
	{
		for touch in touches
		{
			let p = toBackBuffer(touch.location(in: self))
			touchScreen?.onTouchBegan(id: id(for: touch), Double(p.x), Double(p.y))
		}

		guard let touch = touches.first else { return }
		let p = toBackBuffer(touch.location(in: self))
		touchScreen?.onTouchDown(Double(p.x), Double(p.y))
	}

	public override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?)
	{
		for touch in touches
		{
			let p = toBackBuffer(touch.location(in: self))
			touchScreen?.onTouchMoved(id: id(for: touch), Double(p.x), Double(p.y))
		}
		forwardPosition(touches)
	}

	public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?)
	{
		endTouches(touches)

		//So solta quando nao ha mais dedos na tela
		if event?.allTouches?.contains(where: { $0.phase != .ended && $0.phase != .cancelled }) != true
		{
			touchScreen?.onTouchUp()
		}
	}

	public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?)
	{
		endTouches(touches)
		touchScreen?.onTouchUp()
	}

	private func endTouches(_ touches: Set<UITouch>)
	{
		for touch in touches
		{
			let key = ObjectIdentifier(touch)
			if let id = touchIds.removeValue(forKey: key)
			{
				touchScreen?.onTouchEnded(id: id)
			}
		}
	}
}
#endif

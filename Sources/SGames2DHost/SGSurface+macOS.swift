/***********************************************************************
*Name: SGSurfaceViewMac
*Description: the macOS render surface: an NSView (flipped, y-down like the
*             design) showing the CPU back buffer in a CALayer or the Metal
*             drawable in a CAMetalLayer, reporting its size and feeding the
*             engine: the mouse becomes the pointer (SGTouchScreen, in
*             design units) and the keyboard becomes SGInputState keys, so
*             the same scenes play with arrows, WASD, space, enter and ESC.
*             Absorbs what the desktop repository's SGView did.
*Author: Silvano Malfatti
************************************************************************/

#if os(macOS)
import AppKit
import Metal
import QuartzCore
import SGames2D

public final class SGSurfaceViewMac: NSView, SGRenderSurface
{
	public weak var touchScreen: SGTouchScreen?
	public weak var input: SGInputState?
	public weak var viewport: SGViewport?
	public var onResize: ((Int, Int) -> Void)?

	private let displayLayer = CALayer()
	public private(set) var metalLayer: CAMetalLayer?
	private var lastReportedSize = CGSize.zero
	private var tracking: NSTrackingArea?
	private var mouseDown = false

	public override init(frame: NSRect)
	{
		super.init(frame: frame)
		wantsLayer = true
		layer?.backgroundColor = CGColor(colorSpace: CGColorSpaceCreateDeviceRGB(), components: [0, 0, 0, 1])
		displayLayer.magnificationFilter = .nearest
		displayLayer.minificationFilter = .nearest
		displayLayer.contentsGravity = .resize
		displayLayer.contentsScale = 1
		layer?.addSublayer(displayLayer)
	}

	@available(*, unavailable)
	public required init?(coder: NSCoder)
	{
		fatalError("SGSurfaceViewMac: init(coder:) nao suportado")
	}

	//y para baixo, como o design e a SGTouchScreen esperam
	public override var isFlipped: Bool { return true }
	public override var acceptsFirstResponder: Bool { return true }

	public var backBufferSize: (width: Int, height: Int)
	{
		return (max(1, Int(bounds.width.rounded())), max(1, Int(bounds.height.rounded())))
	}

	@discardableResult
	public func enableMetal(device: MTLDevice) -> CAMetalLayer?
	{
		if let existing = metalLayer { return existing }
		let metal = CAMetalLayer()
		metal.device = device
		metal.pixelFormat = .bgra8Unorm
		metal.framebufferOnly = true
		metal.contentsScale = window?.backingScaleFactor ?? 2
		metal.frame = bounds
		metal.drawableSize = CGSize(width: bounds.width * metal.contentsScale, height: bounds.height * metal.contentsScale)
		layer?.addSublayer(metal)
		displayLayer.isHidden = true
		metalLayer = metal
		return metal
	}

	public override func layout()
	{
		super.layout()
		CATransaction.begin()
		CATransaction.setDisableActions(true)
		displayLayer.frame = bounds
		if let metal = metalLayer
		{
			metal.contentsScale = window?.backingScaleFactor ?? metal.contentsScale
			metal.frame = bounds
			metal.drawableSize = CGSize(width: bounds.width * metal.contentsScale, height: bounds.height * metal.contentsScale)
		}
		CATransaction.commit()

		if bounds.size != lastReportedSize
		{
			lastReportedSize = bounds.size
			let size = backBufferSize
			onResize?(size.width, size.height)
		}

		if let old = tracking { removeTrackingArea(old) }
		let area = NSTrackingArea(rect: bounds, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect], owner: self, userInfo: nil)
		addTrackingArea(area)
		tracking = area
	}

	public func present(_ image: CGImage)
	{
		CATransaction.begin()
		CATransaction.setDisableActions(true)
		displayLayer.contents = image
		CATransaction.commit()
	}

	// ---- mouse como ponteiro -----------------------------------------------------

	private func designPoint(_ event: NSEvent) -> SGVector2D
	{
		let p = convert(event.locationInWindow, from: nil)
		guard let viewport = viewport else { return SGVector2D(p) }
		return viewport.screenToDesign(SGVector2D(p))
	}

	public override func mouseDown(with event: NSEvent)
	{
		let p = designPoint(event)
		mouseDown = true
		touchScreen?.onTouchDown(p.x, p.y)
		touchScreen?.onTouchBegan(id: 1, p.x, p.y)
	}

	public override func mouseDragged(with event: NSEvent)
	{
		let p = designPoint(event)
		touchScreen?.onTouchMoved(p.x, p.y)
		touchScreen?.onTouchMoved(id: 1, p.x, p.y)
	}

	public override func mouseMoved(with event: NSEvent)
	{
		let p = designPoint(event)
		touchScreen?.onTouchMoved(p.x, p.y)
	}

	public override func mouseUp(with event: NSEvent)
	{
		let p = designPoint(event)
		if mouseDown
		{
			touchScreen?.onTap(p.x, p.y)
		}
		mouseDown = false
		touchScreen?.onTouchEnded(id: 1)
		touchScreen?.onTouchUp()
	}

	// ---- teclado ---------------------------------------------------------------------

	//keyCode de hardware (NSEvent) -> tecla do motor
	// swiftlint:disable:next cyclomatic_complexity
	public static func key(for keyCode: UInt16) -> SGInputKey?
	{
		switch keyCode
		{
		case 123: return .arrowLeft
		case 124: return .arrowRight
		case 125: return .arrowDown
		case 126: return .arrowUp
		case 49: return .space
		case 53: return .escape
		case 36, 76: return .enter
		case 48: return .tab
		case 13: return .keyW
		case 0: return .keyA
		case 1: return .keyS
		case 2: return .keyD
		default: return nil
		}
	}

	public func handleKey(code: UInt16, down: Bool)
	{
		guard let key = SGSurfaceViewMac.key(for: code) else { return }
		input?.setKey(key, down: down)
		input?.capabilities.hasKeyboard = true
	}

	//So o que se le: controles e as teclas de funcao (area privada) ficam fora
	static func printable(_ characters: String?) -> String
	{
		let kept = (characters ?? "").unicodeScalars.filter
		{
			!CharacterSet.controlCharacters.contains($0) && !(0xF700 ... 0xF8FF).contains($0.value)
		}
		return String(String.UnicodeScalarView(kept))
	}

	public override func keyDown(with event: NSEvent)
	{
		if event.modifierFlags.isDisjoint(with: [.command, .control])
		{
			input?.onText(SGSurfaceViewMac.printable(event.characters))
		}
		if event.isARepeat { return }
		handleKey(code: event.keyCode, down: true)
	}

	public override func keyUp(with event: NSEvent)
	{
		handleKey(code: event.keyCode, down: false)
	}
}
#endif

/***********************************************************************
*Name: SGGameView
*Description: the engine as a SwiftUI view. A container view starts the
*             game host at its first layout with a valid size (the engine
*             needs the real size for the back buffer and the viewport) and
*             the `configure` closure registers the scenes. iOS/tvOS through
*             UIViewRepresentable, macOS through NSViewRepresentable.
*Author: Silvano Malfatti
************************************************************************/

#if canImport(SwiftUI)
import SGames2D
import SwiftUI

#if os(iOS) || os(tvOS)
public final class SGGameContainerView: UIView
{
	public var configure: ((SGEngine) -> Void)?
	public var startScene = 0
	public private(set) var host: SGGameHost?
	private let surface = SGSurfaceView(frame: .zero)

	public override init(frame: CGRect)
	{
		super.init(frame: frame)
		backgroundColor = .black
		surface.autoresizingMask = [.flexibleWidth, .flexibleHeight]
		addSubview(surface)
	}

	@available(*, unavailable)
	public required init?(coder: NSCoder) { fatalError("init(coder:) nao suportado") }

	public override func layoutSubviews()
	{
		super.layoutSubviews()
		surface.frame = bounds
		guard host == nil, bounds.width > 1, bounds.height > 1, let configure = configure else { return }
		let h = SGGameHost(surface: surface, configure: configure)
		host = h
		h.start(at: startScene)
	}
}

public struct SGGameView: UIViewRepresentable
{
	private let configure: (SGEngine) -> Void
	private let startScene: Int

	public init(startScene: Int = 0, configure: @escaping (SGEngine) -> Void)
	{
		self.configure = configure
		self.startScene = startScene
	}

	public func makeUIView(context: Context) -> SGGameContainerView
	{
		let view = SGGameContainerView(frame: .zero)
		view.configure = configure
		view.startScene = startScene
		return view
	}

	public func updateUIView(_ uiView: SGGameContainerView, context: Context) {}
}
#endif

#if os(macOS)
public final class SGGameContainerViewMac: NSView
{
	public var configure: ((SGEngine) -> Void)?
	public var startScene = 0
	public private(set) var host: SGGameHostMac?
	private let surface = SGSurfaceViewMac(frame: .zero)

	public override init(frame: NSRect)
	{
		super.init(frame: frame)
		surface.autoresizingMask = [.width, .height]
		addSubview(surface)
	}

	@available(*, unavailable)
	public required init?(coder: NSCoder) { fatalError("init(coder:) nao suportado") }

	public override var isFlipped: Bool { return true }

	public override func layout()
	{
		super.layout()
		surface.frame = bounds
		guard host == nil, bounds.width > 1, bounds.height > 1, let configure = configure else { return }
		let h = SGGameHostMac(surface: surface, configure: configure)
		host = h
		h.start(at: startScene)
		window?.makeFirstResponder(surface)
	}
}

public struct SGGameView: NSViewRepresentable
{
	private let configure: (SGEngine) -> Void
	private let startScene: Int

	public init(startScene: Int = 0, configure: @escaping (SGEngine) -> Void)
	{
		self.configure = configure
		self.startScene = startScene
	}

	public func makeNSView(context: Context) -> SGGameContainerViewMac
	{
		let view = SGGameContainerViewMac(frame: .zero)
		view.configure = configure
		view.startScene = startScene
		return view
	}

	public func updateNSView(_ nsView: SGGameContainerViewMac, context: Context) {}
}
#endif
#endif

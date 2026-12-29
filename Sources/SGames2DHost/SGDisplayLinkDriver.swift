/***********************************************************************
*Name: SGDisplayLinkDriver
*Description: drives the engine from a CADisplayLink on the main thread,
*             synchronised with the display refresh. Each callback hands the
*             engine the real time since the previous one; the engine turns
*             it into fixed logic steps. The display may run at 60 or 120 Hz
*             (ProMotion); the logic rate does not change. stop() pauses the
*             callbacks (app in the background); start() resumes and the
*             first delta after a stop is one display period, not the gap.
*             On a Mac the link belongs to the game view and follows it from
*             one display to another; before macOS 14 there is no such link
*             and a 60 Hz timer stands in for it.
*Author: Silvano Malfatti
************************************************************************/

import Foundation
import SGames2D
import QuartzCore
#if os(macOS)
import AppKit
#endif

public final class SGDisplayLinkDriver
{
	private weak var engine: SGEngine?

	//O CADisplayLink retem o alvo: um proxy fraco evita o ciclo com o driver
	@available(macOS 14.0, *)
	private final class Target: NSObject
	{
		weak var driver: SGDisplayLinkDriver?

		@objc func onFrame(_ link: CADisplayLink)
		{
			driver?.onFrame(link)
		}
	}

	//CADisplayLink; o tipo so existe no Mac a partir do 14
	private var link: AnyObject?
	private var lastTimestamp: CFTimeInterval = 0

	#if os(macOS)
	private weak var view: NSView?
	//Sem a view, ou no macOS 13: um Timer no run loop principal. Ele acorda
	//com ate 4 ms de erro para cada lado, que o passo fixo absorve
	private var timer: Timer?
	private var lastTime: TimeInterval = 0
	public var timerFrameRate: Double = 60
	#endif

	public init(engine: SGEngine)
	{
		self.engine = engine
	}

	#if os(macOS)
	public init(engine: SGEngine, view: NSView)
	{
		self.engine = engine
		self.view = view
	}
	#endif

	deinit
	{
		stop()
	}

	/***********************************************************
	*Name: start
	*Description: begins (or resumes) the callbacks on the main run loop.
	*Parameters: ClosedRange<Float> (display rates the app is happy with;
	*            the system picks inside it), Float (preferred rate)
	*Return: none
	************************************************************/
	public func start(frameRate: ClosedRange<Float> = 30 ... 120, preferred: Float = 60)
	{
		#if os(iOS) || os(tvOS)
		guard link == nil else { return }

		let target = Target()
		target.driver = self

		run(CADisplayLink(target: target, selector: #selector(Target.onFrame(_:))), frameRate, preferred)
		#endif

		#if os(macOS)
		guard timer == nil, link == nil else { return }
		if #available(macOS 14.0, *), let view = view
		{
			let target = Target()
			target.driver = self
			run(view.displayLink(target: target, selector: #selector(Target.onFrame(_:))), frameRate, preferred)
			return
		}
		lastTime = 0
		let t = Timer(timeInterval: 1.0 / max(1, timerFrameRate), repeats: true)
		{
			[weak self] _ in
			guard let self = self else { return }
			let now = ProcessInfo.processInfo.systemUptime
			let delta = self.lastTime == 0 ? 1.0 / self.timerFrameRate : now - self.lastTime
			self.lastTime = now
			self.engine?.tick(delta)
		}
		RunLoop.main.add(t, forMode: .common)
		timer = t
		#endif
	}

	@available(macOS 14.0, *)
	private func run(_ link: CADisplayLink, _ frameRate: ClosedRange<Float>, _ preferred: Float)
	{
		link.preferredFrameRateRange = CAFrameRateRange(minimum: frameRate.lowerBound,
		                                                maximum: frameRate.upperBound,
		                                                preferred: preferred)
		lastTimestamp = 0
		link.add(to: .main, forMode: .common)
		self.link = link
	}

	public func stop()
	{
		if #available(macOS 14.0, *) { (link as? CADisplayLink)?.invalidate() }
		link = nil
		lastTimestamp = 0

		#if os(macOS)
		timer?.invalidate()
		timer = nil
		lastTime = 0
		#endif
	}

	@available(macOS 14.0, *)
	private func onFrame(_ link: CADisplayLink)
	{
		//Primeiro quadro apos start(): um periodo da tela, nao o tempo parado
		let delta = lastTimestamp == 0 ? link.duration : link.timestamp - lastTimestamp
		lastTimestamp = link.timestamp
		engine?.tick(delta)
	}
}

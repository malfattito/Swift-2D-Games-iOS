/***********************************************************************
*Name: SGDisplayLinkDriver
*Description: drives the engine from a CADisplayLink on the main thread,
*             synchronised with the display refresh. Each callback hands the
*             engine the real time since the previous one; the engine turns
*             it into fixed logic steps. The display may run at 60 or 120 Hz
*             (ProMotion); the logic rate does not change. stop() pauses the
*             callbacks (app in the background); start() resumes and the
*             first delta after a stop is one display period, not the gap.
*Author: Silvano Malfatti
************************************************************************/

import Foundation
import SGames2D
#if os(iOS) || os(tvOS)
import QuartzCore
#endif

public final class SGDisplayLinkDriver
{
	private weak var engine: SGEngine?

	#if os(iOS) || os(tvOS)
	//O CADisplayLink retem o alvo: um proxy fraco evita o ciclo com o driver
	private final class Target: NSObject
	{
		weak var driver: SGDisplayLinkDriver?

		@objc func onFrame(_ link: CADisplayLink)
		{
			driver?.onFrame(link)
		}
	}

	private var link: CADisplayLink?
	private var lastTimestamp: CFTimeInterval = 0
	#endif

	public init(engine: SGEngine)
	{
		self.engine = engine
	}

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

		let link = CADisplayLink(target: target, selector: #selector(Target.onFrame(_:)))
		if #available(iOS 15.0, tvOS 15.0, *)
		{
			link.preferredFrameRateRange = CAFrameRateRange(minimum: frameRate.lowerBound,
			                                                maximum: frameRate.upperBound,
			                                                preferred: preferred)
		}
		lastTimestamp = 0
		link.add(to: .main, forMode: .common)
		self.link = link
		#endif
	}

	public func stop()
	{
		#if os(iOS) || os(tvOS)
		link?.invalidate()
		link = nil
		lastTimestamp = 0
		#endif
	}

	#if os(iOS) || os(tvOS)
	private func onFrame(_ link: CADisplayLink)
	{
		//Primeiro quadro apos start(): um periodo da tela, nao o tempo parado
		let delta = lastTimestamp == 0 ? link.duration : link.timestamp - lastTimestamp
		lastTimestamp = link.timestamp
		engine?.tick(delta)
	}
	#endif
}

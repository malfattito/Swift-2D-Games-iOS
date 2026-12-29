/***********************************************************************
*Name: SGGameHost
*Description: everything an iOS or tvOS app needs to run the engine in a
*             surface view: the engine sized to the view, the viewport and
*             safe area wiring, the renderer (Metal when there is a GPU),
*             the display link, the motion and controller drivers, haptics,
*             the audio session and the app lifecycle (pause and resume in
*             the background, purge on memory warnings). The view controller
*             and SGGameView are thin wrappers over it.
*Author: Silvano Malfatti
************************************************************************/

#if os(iOS) || os(tvOS)
import Foundation
import Metal
import SGames2D
import UIKit

public final class SGGameHost
{
	public let engine: SGEngine
	public let surface: SGSurfaceView
	private let motion: SGMotionDriver
	private let display: SGDisplayLinkDriver
	private let gamepad: SGGameControllerDriver
	private var observers: [NSObjectProtocol] = []

	/***********************************************************
	*Name: init
	*Description: builds the engine for the surface's current size. Call once
	*             the view has a valid size (its first layout). `configure`
	*             registers the scenes and tunes the engine before start.
	*Parameters: SGSurfaceView, (SGEngine) -> Void
	*Return: SGGameHost
	************************************************************/
	public init(surface: SGSurfaceView, configure: (SGEngine) -> Void)
	{
		self.surface = surface
		let size = surface.backBufferSize
		engine = SGEngine(width: size.width, height: size.height, offscreen: false)

		SGAudioSession.configure()

		surface.touchScreen = engine.touchScreen
		surface.viewport = engine.viewport
		surface.onResize = { [weak engine] largura, altura in
			engine?.windowManager?.requestResolution(largura, altura)
		}
		surface.onSafeAreaChange = { [weak engine] insets in
			engine?.viewport.safeInsets = insets
		}
		engine.windowManager?.surface = surface

		#if os(tvOS)
		//TV: zona segura de 5% (overscan), sem toque, foco por controle remoto
		engine.viewport.safeAreaFraction = 0.05
		engine.input.capabilities.hasTouch = false
		#endif

		//Metal quando ha GPU; SG_RENDERER=cg forca o back buffer CoreGraphics
		let forceCoreGraphics = ProcessInfo.processInfo.environment["SG_RENDERER"] == "cg"
		if !forceCoreGraphics, let device = MTLCreateSystemDefaultDevice(),
		   let metal = SGMetalRenderer(device: device), let layer = surface.enableMetal(device: device)
		{
			metal.layer = layer
			engine.renderer = metal
			SGLog.info("SGGameHost: renderer Metal (\(device.name))")
		}
		else
		{
			SGLog.info("SGGameHost: renderer CoreGraphics")
		}

		motion = SGMotionDriver(engine: engine)
		gamepad = SGGameControllerDriver()
		display = SGDisplayLinkDriver(engine: engine)

		engine.inputMap.bindTilt()
		engine.inputSources.append(SGTilt(accelerometer: engine.accelerometer))
		engine.inputSources.append(gamepad)
		engine.services.haptics = SGUIKitHaptics()
		#if os(iOS)
		engine.services.sensors = SGCoreMotionSensors()
		#endif

		configure(engine)

		let center = NotificationCenter.default
		observers = [
			center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main)
			{
				[weak self] _ in self?.pause()
			},
			center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main)
			{
				[weak self] _ in self?.resume()
			},
			center.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main)
			{
				[weak self] _ in
				self?.engine.services.assets.purgeUnreferenced()
				self?.engine.services.audio.purgePreloaded()
			}
		]
	}

	deinit
	{
		for o in observers { NotificationCenter.default.removeObserver(o) }
		stop()
	}

	public func start(at index: Int = 0)
	{
		motion.start()
		engine.start(at: index)
		display.start()
	}

	public func start(with key: SGSceneKey)
	{
		motion.start()
		engine.start(with: key)
		display.start()
	}

	public func pause()
	{
		display.stop()
		engine.pause()
		motion.stop()
	}

	public func resume()
	{
		guard engine.isPaused else { return }
		motion.start()
		engine.resume()
		display.start()
	}

	public func stop()
	{
		display.stop()
		motion.stop()
		engine.finish()
	}
}
#endif

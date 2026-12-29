/***********************************************************************
*Name: SGGameHostMac
*Description: the macOS counterpart of SGGameHost: engine sized to the
*             surface view, Metal when there is a GPU, a timer-driven frame
*             loop, keyboard and mouse through the surface, physical
*             controllers, and the window/app lifecycle (pause when the app
*             hides). No tilt, no haptics: they are no-ops on the Mac.
*Author: Silvano Malfatti
************************************************************************/

#if os(macOS)
import AppKit
import Foundation
import Metal
import SGames2D

public final class SGGameHostMac
{
	public let engine: SGEngine
	public let surface: SGSurfaceViewMac
	private let display: SGDisplayLinkDriver
	private let gamepad: SGGameControllerDriver
	private var observers: [NSObjectProtocol] = []

	public init(surface: SGSurfaceViewMac, configure: (SGEngine) -> Void)
	{
		self.surface = surface
		let size = surface.backBufferSize
		engine = SGEngine(width: size.width, height: size.height, offscreen: false)

		surface.touchScreen = engine.touchScreen
		surface.input = engine.input
		surface.viewport = engine.viewport
		surface.onResize = { [weak engine] largura, altura in
			engine?.windowManager?.requestResolution(largura, altura)
		}
		engine.windowManager?.surface = surface
		engine.input.capabilities.hasTouch = false
		engine.input.capabilities.hasKeyboard = true

		let forceCoreGraphics = ProcessInfo.processInfo.environment["SG_RENDERER"] == "cg"
		if !forceCoreGraphics, let device = MTLCreateSystemDefaultDevice(),
		   let metal = SGMetalRenderer(device: device), let layer = surface.enableMetal(device: device)
		{
			metal.layer = layer
			engine.renderer = metal
			SGLog.info("SGGameHostMac: renderer Metal (\(device.name))")
		}
		else
		{
			SGLog.info("SGGameHostMac: renderer CoreGraphics")
		}

		gamepad = SGGameControllerDriver()
		display = SGDisplayLinkDriver(engine: engine, view: surface)
		engine.inputSources.append(gamepad)

		configure(engine)

		let center = NotificationCenter.default
		observers = [
			center.addObserver(forName: NSApplication.didHideNotification, object: nil, queue: .main) { [weak self] _ in self?.pause() },
			center.addObserver(forName: NSApplication.didUnhideNotification, object: nil, queue: .main) { [weak self] _ in self?.resume() }
		]
	}

	deinit
	{
		for o in observers { NotificationCenter.default.removeObserver(o) }
		stop()
	}

	public func start(at index: Int = 0)
	{
		engine.start(at: index)
		display.start()
	}

	public func pause()
	{
		display.stop()
		engine.pause()
	}

	public func resume()
	{
		guard engine.isPaused else { return }
		engine.resume()
		display.start()
	}

	public func stop()
	{
		display.stop()
		engine.finish()
	}
}
#endif

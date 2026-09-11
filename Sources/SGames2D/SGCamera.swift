/***********************************************************************
*Name: SGCamera
*Description: where the world is looked at from. Position is the world
*             point shown at the viewport centre; zoom and rotation apply
*             around it; bounds keep the view inside the world. The camera
*             remembers its state at the start of the fixed step so a frame
*             drawn between steps can interpolate (snap() opts out after a
*             teleport). Same maths as the Dart Camera.
*Author: Silvano Malfatti
************************************************************************/

import CoreGraphics
import Foundation

public struct SGCameraState
{
	public let position: SGVector2D
	public let zoom: Double
	public let rotation: Double
	public let bounds: CGRect?
}

public final class SGCamera
{
	public static let minZoom = 1e-6

	public let viewport: SGViewport
	public var position: SGVector2D
	public var rotation = 0.0
	public var bounds: CGRect?

	public var zoom = 1.0
	{
		didSet { if zoom <= SGCamera.minZoom { zoom = SGCamera.minZoom } }
	}

	//Estado no inicio do passo corrente, para a interpolacao de render
	private var previousPosition = SGVector2D.zero
	private var previousZoom = 1.0
	private var previousRotation = 0.0
	private var hasPrevious = false

	public init(viewport: SGViewport)
	{
		self.viewport = viewport
		position = viewport.center
	}

	public func recordStep()
	{
		previousPosition = position
		previousZoom = zoom
		previousRotation = rotation
		hasPrevious = true
	}

	public func snap()
	{
		hasPrevious = false
	}

	public func interpolatedPosition(_ alpha: Double) -> SGVector2D
	{
		if !hasPrevious || alpha >= 1 { return position }
		return previousPosition.lerp(position, alpha)
	}

	public func interpolatedZoom(_ alpha: Double) -> Double
	{
		if !hasPrevious || alpha >= 1 { return zoom }
		return previousZoom + (zoom - previousZoom) * alpha
	}

	public func interpolatedRotation(_ alpha: Double) -> Double
	{
		if !hasPrevious || alpha >= 1 { return rotation }
		return previousRotation + (rotation - previousRotation) * alpha
	}

	//A matriz mundo -> design: centro, zoom, -rotacao, -posicao (aplicada
	//primeiro aos pontos), como o pushCamera do Dart
	public func transform(alpha: Double = 1) -> CGAffineTransform
	{
		let p = interpolatedPosition(alpha)
		let z = interpolatedZoom(alpha)
		let r = interpolatedRotation(alpha)
		let center = viewport.center

		return CGAffineTransform(translationX: CGFloat(center.x), y: CGFloat(center.y))
			.scaledBy(x: CGFloat(z), y: CGFloat(z))
			.rotated(by: CGFloat(-r))
			.translatedBy(x: CGFloat(-p.x), y: CGFloat(-p.y))
	}

	//O retangulo do mundo que aparece na tela (sem rotacao)
	public var visibleWorldRect: CGRect
	{
		let visible = viewport.visibleRect
		let center = viewport.center
		let halfW = Double(visible.width) / (2 * zoom)
		let halfH = Double(visible.height) / (2 * zoom)
		let centerOffsetX = (Double(visible.midX) - center.x) / zoom
		let centerOffsetY = (Double(visible.midY) - center.y) / zoom
		return CGRect(x: position.x + centerOffsetX - halfW, y: position.y + centerOffsetY - halfH,
		              width: halfW * 2, height: halfH * 2)
	}

	public func worldToDesign(_ world: SGVector2D) -> SGVector2D
	{
		var p = world - position
		if rotation != 0 { p = p.rotated(by: -rotation) }
		return p * zoom + viewport.center
	}

	public func designToWorld(_ design: SGVector2D) -> SGVector2D
	{
		var p = (design - viewport.center) / zoom
		if rotation != 0 { p = p.rotated(by: rotation) }
		return p + position
	}

	public func screenToWorld(_ screen: SGVector2D) -> SGVector2D
	{
		return designToWorld(viewport.screenToDesign(screen))
	}

	//Vai direto ao alvo (teleporte: sem interpolar)
	public func lookAt(_ target: SGVector2D)
	{
		position = target
		applyBounds()
		snap()
	}

	//Aproxima-se do alvo; smoothing 1 = gruda, 0.1 = suave
	public func follow(_ target: SGVector2D, smoothing: Double = 1)
	{
		position = position.lerp(target, min(1, max(0, smoothing)))
		applyBounds()
	}

	public func reset()
	{
		position = viewport.center
		zoom = 1
		rotation = 0
		bounds = nil
		snap()
	}

	public func save() -> SGCameraState
	{
		return SGCameraState(position: position, zoom: zoom, rotation: rotation, bounds: bounds)
	}

	public func restore(_ state: SGCameraState)
	{
		position = state.position
		zoom = state.zoom
		rotation = state.rotation
		bounds = state.bounds
		snap()
	}

	private func applyBounds()
	{
		guard let b = bounds else { return }

		let halfW = Double(viewport.visibleRect.width) / (2 * zoom)
		let halfH = Double(viewport.visibleRect.height) / (2 * zoom)
		let minX = Double(b.minX) + halfW
		let maxX = Double(b.maxX) - halfW
		let minY = Double(b.minY) + halfH
		let maxY = Double(b.maxY) - halfH

		position = SGVector2D(maxX < minX ? Double(b.midX) : min(maxX, max(minX, position.x)),
		                      maxY < minY ? Double(b.midY) : min(maxY, max(minY, position.y)))
	}
}

/***********************************************************************
*Name: SGRecordingRenderer
*Description: an SGRenderer that draws nothing and records every call with
*             the transform and the cull rectangle the real renderer would
*             use (the same SGRenderStack). Serialised, the recording is a
*             draw list in the exact text form of the Dart engine's
*             goldens, so a scene can be checked without pixels and the two
*             engines can be checked against each other.
*Author: Silvano Malfatti
************************************************************************/

import CoreGraphics
import Foundation
import SGames2D

public final class SGRecordingRenderer: SGRenderer
{
	public private(set) var calls: [SGDrawCall] = []
	private let stack = SGRenderStack()
	private var visible: CGRect?

	public var interpolation = 1.0

	public init() {}

	public var cullRect: CGRect { return stack.cull }
	public var depth: Int { return stack.depth }
	public var transform: CGAffineTransform { return stack.current }
	public var pushes: Int { return stack.pushes }
	public var visibleRect: CGRect? { return visible }

	public var drawCalls: [SGDrawCall] { return calls.filter { $0.isDrawing } }

	public func ofKind(_ kind: SGDrawCallKind) -> [SGDrawCall]
	{
		return calls.filter { $0.kind == kind }
	}

	public func clearCalls()
	{
		calls.removeAll()
	}

	private func record(_ kind: SGDrawCallKind, _ arguments: String, textureId: String? = nil)
	{
		calls.append(SGDrawCall(kind, arguments, stack.current, textureId: textureId))
	}

	// ---- quadro ---------------------------------------------------------------

	public func begin(viewport: SGViewport, clearColor: SGColor)
	{
		stack.reset(cull: viewport.visibleRect)
		visible = viewport.visibleRect
		record(.begin, "visible=\(SGDrawListFormat.rect(stack.cull)) clear=\(SGDrawListFormat.color(clearColor))")
	}

	public func end()
	{
		precondition(stack.depth == 0, "SGRecordingRenderer.end: \(stack.depth) push sem pop")
		record(.end, "")
	}

	// ---- pilha ----------------------------------------------------------------

	public func pushCamera(_ camera: SGCamera)
	{
		let position = camera.interpolatedPosition(interpolation)
		let zoom = camera.interpolatedZoom(interpolation)
		let rotation = camera.interpolatedRotation(interpolation)
		stack.pushLocal(camera.transform(alpha: interpolation))
		record(.pushCamera, "position=\(SGDrawListFormat.vector(position)) zoom=\(SGDrawListFormat.number(zoom)) " +
		       "rotation=\(SGDrawListFormat.number(rotation)) cull=\(SGDrawListFormat.rect(stack.cull))")
	}

	public func pushTransform(translation: SGVector2D, rotation: Double, scale: SGVector2D)
	{
		stack.pushLocal(CGAffineTransform.compose(x: translation.x, y: translation.y, rotation: rotation,
		                                          scaleX: scale.x, scaleY: scale.y))
		record(.pushTransform, "translation=\(SGDrawListFormat.vector(translation)) rotation=\(SGDrawListFormat.number(rotation)) " +
		       "scale=\(SGDrawListFormat.vector(scale)) cull=\(SGDrawListFormat.rect(stack.cull))")
	}

	public func pushAffine(_ transform: CGAffineTransform)
	{
		stack.pushLocal(transform)
		record(.pushAffine, "matrix=\(SGDrawListFormat.transform(transform)) cull=\(SGDrawListFormat.rect(stack.cull))")
	}

	public func pushClipRect(_ rect: CGRect)
	{
		stack.pushClip(rect)
		record(.pushClipRect, "rect=\(SGDrawListFormat.rect(rect)) cull=\(SGDrawListFormat.rect(stack.cull))")
	}

	public func pushClipPolygon(_ points: [SGVector2D])
	{
		stack.pushClip(CGRect.boundsOf(points))
		record(.pushClipPolygon, "points=\(SGDrawListFormat.points(points)) cull=\(SGDrawListFormat.rect(stack.cull))")
	}

	public func pop()
	{
		precondition(stack.pop() != nil, "SGRecordingRenderer.pop: nada para desempilhar")
		record(.pop, "")
	}

	// ---- desenho --------------------------------------------------------------

	public func drawImage(_ texture: SGImage, source: CGRect, position: SGVector2D, anchor: SGVector2D,
	                      scale: SGVector2D, rotation: Double, flipX: Bool, flipY: Bool, opacity: Double, tint: SGColor?)
	{
		var parts = [texture.id, "src=\(SGDrawListFormat.rect(source))",
		             "at=\(SGDrawListFormat.vector(position))", "anchor=\(SGDrawListFormat.vector(anchor))"]
		if scale != .one { parts.append("scale=\(SGDrawListFormat.vector(scale))") }
		if rotation != 0 { parts.append("rotation=\(SGDrawListFormat.number(rotation))") }
		if flipX { parts.append("flipX") }
		if flipY { parts.append("flipY") }
		if opacity != 1 { parts.append("opacity=\(SGDrawListFormat.number(opacity))") }
		if let tint = tint { parts.append("tint=\(SGDrawListFormat.color(tint))") }
		record(.image, parts.joined(separator: " "), textureId: texture.id)
	}

	public func drawImageRect(_ texture: SGImage, source: CGRect, destination: CGRect, opacity: Double)
	{
		var parts = [texture.id, "src=\(SGDrawListFormat.rect(source))", "dst=\(SGDrawListFormat.rect(destination))"]
		if opacity != 1 { parts.append("opacity=\(SGDrawListFormat.number(opacity))") }
		record(.imageRect, parts.joined(separator: " "), textureId: texture.id)
	}

	public func drawImageParallelogram(_ texture: SGImage, source: CGRect, origin: SGVector2D,
	                                   edge: SGVector2D, rise: SGVector2D, opacity: Double)
	{
		var parts = [texture.id, "src=\(SGDrawListFormat.rect(source))", "origin=\(SGDrawListFormat.vector(origin))",
		             "edge=\(SGDrawListFormat.vector(edge))", "rise=\(SGDrawListFormat.vector(rise))"]
		if opacity != 1 { parts.append("opacity=\(SGDrawListFormat.number(opacity))") }
		record(.parallelogram, parts.joined(separator: " "), textureId: texture.id)
	}

	public func drawRect(_ rect: CGRect, _ paint: SGPaint)
	{
		record(.rect, "\(SGDrawListFormat.rect(rect)) \(SGDrawListFormat.paint(paint))")
	}

	public func drawCircle(center: SGVector2D, radius: Double, _ paint: SGPaint)
	{
		record(.circle, "\(SGDrawListFormat.vector(center)) r=\(SGDrawListFormat.number(radius)) \(SGDrawListFormat.paint(paint))")
	}

	public func drawLine(from: SGVector2D, to: SGVector2D, _ paint: SGPaint)
	{
		record(.line, "\(SGDrawListFormat.vector(from)) -> \(SGDrawListFormat.vector(to)) \(SGDrawListFormat.paint(paint))")
	}

	public func drawPolygon(_ points: [SGVector2D], _ paint: SGPaint)
	{
		record(.polygon, "\(SGDrawListFormat.points(points)) \(SGDrawListFormat.paint(paint))")
	}

	public func drawText(_ text: String, at position: SGVector2D, style: SGTextStyle)
	{
		record(.text, "\"\(text)\" at=\(SGDrawListFormat.vector(position)) \(SGDrawListFormat.textStyle(style))")
	}

	//Deterministico e independente de fonte, como no Dart: meio corpo por letra
	public func measureText(_ text: String, style: SGTextStyle) -> SGVector2D
	{
		return SGVector2D(Double(text.count) * style.fontSize * 0.5, style.fontSize)
	}
}

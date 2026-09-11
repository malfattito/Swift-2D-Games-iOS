/***********************************************************************
*Name: SGAffine
*Description: 2D transform helpers over CGAffineTransform, with the same
*             conventions as the Dart Affine2D: x' = a*x + c*y + tx,
*             y' = b*x + d*y + ty; compose(x, y, rotation, scale) applies
*             the scale first, then the rotation, then the translation.
*             SGRenderStack keeps the transform and the cull rectangle of
*             every push, shared by the real renderer and the recording one.
*Author: Silvano Malfatti
************************************************************************/

import CoreGraphics
import Foundation

public enum SGRect
{
	//"Tudo": o cull antes de qualquer viewport (o Rect.largest do Dart)
	public static let largest = CGRect(x: -1e9, y: -1e9, width: 2e9, height: 2e9)
}

extension CGAffineTransform
{
	//Escala, depois rotacao, depois translacao (a ordem do setCompose do Dart)
	public static func compose(x: Double, y: Double, rotation: Double = 0,
	                           scaleX: Double = 1, scaleY: Double = 1) -> CGAffineTransform
	{
		var t = CGAffineTransform(translationX: CGFloat(x), y: CGFloat(y))
		if rotation != 0
		{
			t = t.rotated(by: CGFloat(rotation))
		}
		if scaleX != 1 || scaleY != 1
		{
			t = t.scaledBy(x: CGFloat(scaleX), y: CGFloat(scaleY))
		}
		return t
	}

	//Caixa envolvente do retangulo transformado
	public func boundsOf(_ rect: CGRect) -> CGRect
	{
		if rect == SGRect.largest { return rect }
		return rect.applying(self)
	}

	//O cull do espaco pai expresso no espaco local (inverso desta transformacao)
	public func inverseCullBounds(_ cull: CGRect) -> CGRect
	{
		if cull == SGRect.largest { return cull }

		let det = a * d - b * c
		if abs(det) < 1e-12
		{
			return SGRect.largest
		}

		return cull.applying(inverted())
	}

	public func apply(_ p: SGVector2D) -> SGVector2D
	{
		return SGVector2D(p.cgPoint.applying(self))
	}
}

//Um nivel da pilha: a transformacao acumulada e o cull antes do push
public struct SGRenderFrame
{
	public let transform: CGAffineTransform
	public let cull: CGRect
}

public final class SGRenderStack
{
	public private(set) var current = CGAffineTransform.identity
	public private(set) var cull = SGRect.largest
	private var frames: [SGRenderFrame] = []
	public private(set) var pushes = 0

	public init() {}

	public var depth: Int { return frames.count }

	public func reset(cull: CGRect)
	{
		current = .identity
		self.cull = cull
		frames.removeAll()
	}

	//Empilha uma transformacao local: current = current * local (o local
	//e aplicado primeiro aos pontos) e o cull passa para o espaco local
	public func pushLocal(_ local: CGAffineTransform)
	{
		save()
		current = local.concatenating(current)
		cull = local.inverseCullBounds(cull)
	}

	public func pushClip(_ rect: CGRect)
	{
		save()
		cull = cull.intersection(rect)
		if cull.isNull { cull = .zero }
	}

	@discardableResult
	public func pop() -> SGRenderFrame?
	{
		guard let frame = frames.popLast() else { return nil }
		current = frame.transform
		cull = frame.cull
		return frame
	}

	private func save()
	{
		pushes += 1
		frames.append(SGRenderFrame(transform: current, cull: cull))
	}
}

extension CGRect
{
	public static func boundsOf(_ points: [SGVector2D]) -> CGRect
	{
		guard let first = points.first else { return .zero }
		var minX = first.x, minY = first.y, maxX = first.x, maxY = first.y
		for p in points.dropFirst()
		{
			minX = min(minX, p.x); minY = min(minY, p.y)
			maxX = max(maxX, p.x); maxY = max(maxY, p.y)
		}
		return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
	}

	//Separa de um cull "largest" um retangulo que de fato limita algo
	public var isUnbounded: Bool { return self == SGRect.largest }
}

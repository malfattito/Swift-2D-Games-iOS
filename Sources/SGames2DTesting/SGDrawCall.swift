/***********************************************************************
*Name: SGDrawCall
*Description: one recorded renderer call: its kind, its arguments already
*             formatted, and the transform in force when it was made. The
*             line form "kind(args) @transform" is what the goldens hold.
*Author: Silvano Malfatti
************************************************************************/

import CoreGraphics
import Foundation
import SGames2D

public enum SGDrawCallKind: String
{
	case begin, end, pushCamera, pushTransform, pushAffine, pushClipRect, pushClipPolygon, pop
	case image, imageRect, parallelogram, rect, circle, line, polygon, text

	public var isDrawing: Bool
	{
		switch self
		{
		case .image, .imageRect, .parallelogram, .rect, .circle, .line, .polygon, .text: return true
		default: return false
		}
	}

	public var isPush: Bool
	{
		switch self
		{
		case .pushCamera, .pushTransform, .pushAffine, .pushClipRect, .pushClipPolygon: return true
		default: return false
		}
	}
}

public struct SGDrawCall: CustomStringConvertible
{
	public let kind: SGDrawCallKind
	public let arguments: String
	public let transform: CGAffineTransform

	//O que a chamada de imagem desenhou, para os testes que contam texturas
	public let textureId: String?

	public init(_ kind: SGDrawCallKind, _ arguments: String, _ transform: CGAffineTransform, textureId: String? = nil)
	{
		self.kind = kind
		self.arguments = arguments
		self.transform = transform
		self.textureId = textureId
	}

	public var isDrawing: Bool { return kind.isDrawing }

	public var description: String
	{
		return "\(kind.rawValue)(\(arguments)) @\(SGDrawListFormat.transform(transform))"
	}
}

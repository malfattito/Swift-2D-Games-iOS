/***********************************************************************
*Name: SGViewport
*Description: the design resolution and how it lands on the screen. Scenes
*             are written in design units (1920x1080 by default); the
*             viewport turns them into screen points with one of four
*             policies, keeps the visible design rectangle (larger than the
*             design under fill/expand) and a safe rectangle for the HUD,
*             inset by a fraction (TV overscan) and by the host's safe area
*             (notch, home indicator, hinge), reported in screen points.
*             A mirror of the Dart Viewport, plus the safe insets.
*Author: Silvano Malfatti
************************************************************************/

import CoreGraphics
import Foundation

public enum SGViewportPolicy
{
	//Cabe inteiro, com barras (letterbox) quando a proporcao difere
	case fit
	//Cobre a tela inteira, cortando as bordas do design
	case fill
	//Estica cada eixo; deforma quando a proporcao difere
	case stretch
	//Como fit, mas a area visivel cresce para preencher a tela (mostra mais)
	case expand
}

public struct SGEdgeInsets: Equatable
{
	public var top: Double
	public var left: Double
	public var bottom: Double
	public var right: Double

	public init(top: Double = 0, left: Double = 0, bottom: Double = 0, right: Double = 0)
	{
		self.top = top; self.left = left; self.bottom = bottom; self.right = right
	}

	public static let zero = SGEdgeInsets()
}

public final class SGViewport
{
	public let designSize: CGSize
	public let policy: SGViewportPolicy
	public private(set) var screenSize: CGSize

	//Fracao de cada borda reservada (5% em TV); em unidades de design
	public var safeAreaFraction: Double
	{
		didSet { recompute() }
	}

	//Area segura do aparelho, em pontos de TELA (notch, indicador de inicio,
	//dobradica); convertida para o design ao calcular safeRect
	public var safeInsets = SGEdgeInsets.zero
	{
		didSet { recompute() }
	}

	public private(set) var scaleX = 1.0
	public private(set) var scaleY = 1.0
	public private(set) var offset = SGVector2D.zero
	public private(set) var visibleRect = CGRect.zero
	public private(set) var safeRect = CGRect.zero

	public init(designSize: CGSize = CGSize(width: 1920, height: 1080),
	            screenSize: CGSize, policy: SGViewportPolicy = .fit, safeAreaFraction: Double = 0)
	{
		self.designSize = designSize
		self.screenSize = screenSize
		self.policy = policy
		self.safeAreaFraction = safeAreaFraction
		recompute()
	}

	public var scale: Double { return scaleX }
	public var width: Double { return Double(designSize.width) }
	public var height: Double { return Double(designSize.height) }
	public var center: SGVector2D { return SGVector2D(width / 2, height / 2) }
	public var designRect: CGRect { return CGRect(x: 0, y: 0, width: designSize.width, height: designSize.height) }

	//Transformacao design -> tela
	public var screenTransform: CGAffineTransform
	{
		return CGAffineTransform(a: CGFloat(scaleX), b: 0, c: 0, d: CGFloat(scaleY),
		                         tx: CGFloat(offset.x), ty: CGFloat(offset.y))
	}

	//A parte da tela (em pontos) que o design ocupa
	public var screenVisibleRect: CGRect
	{
		return visibleRect.applying(screenTransform)
	}

	public func resize(_ screenSize: CGSize)
	{
		if screenSize == self.screenSize { return }
		self.screenSize = screenSize
		recompute()
	}

	public func designToScreen(_ p: SGVector2D) -> SGVector2D
	{
		return SGVector2D(p.x * scaleX + offset.x, p.y * scaleY + offset.y)
	}

	public func screenToDesign(_ p: SGVector2D) -> SGVector2D
	{
		return SGVector2D((p.x - offset.x) / scaleX, (p.y - offset.y) / scaleY)
	}

	private func recompute()
	{
		let sw = Double(screenSize.width)
		let sh = Double(screenSize.height)
		let dw = width
		let dh = height

		guard sw > 0, sh > 0, dw > 0, dh > 0 else
		{
			scaleX = 1; scaleY = 1
			offset = .zero
			visibleRect = designRect
			safeRect = visibleRect
			return
		}

		switch policy
		{
		case .stretch:
			scaleX = sw / dw
			scaleY = sh / dh
			offset = .zero
			visibleRect = designRect

		case .fit:
			let s = min(sw / dw, sh / dh)
			scaleX = s; scaleY = s
			offset = SGVector2D((sw - dw * s) / 2, (sh - dh * s) / 2)
			visibleRect = designRect

		case .fill:
			let s = max(sw / dw, sh / dh)
			scaleX = s; scaleY = s
			offset = SGVector2D((sw - dw * s) / 2, (sh - dh * s) / 2)
			visibleRect = CGRect(x: -offset.x / s, y: -offset.y / s, width: sw / s, height: sh / s)

		case .expand:
			let s = min(sw / dw, sh / dh)
			scaleX = s; scaleY = s
			offset = SGVector2D((sw - dw * s) / 2, (sh - dh * s) / 2)
			visibleRect = CGRect(x: -offset.x / s, y: -offset.y / s, width: sw / s, height: sh / s)
		}

		//Zona segura: a fracao (TV) e a area segura do aparelho, a que for maior
		//em cada lado, tudo em unidades de design
		let fracX = Double(visibleRect.width) * safeAreaFraction
		let fracY = Double(visibleRect.height) * safeAreaFraction
		let left = max(fracX, safeInsets.left / scaleX)
		let right = max(fracX, safeInsets.right / scaleX)
		let top = max(fracY, safeInsets.top / scaleY)
		let bottom = max(fracY, safeInsets.bottom / scaleY)

		safeRect = CGRect(x: visibleRect.minX + CGFloat(left),
		                  y: visibleRect.minY + CGFloat(top),
		                  width: visibleRect.width - CGFloat(left + right),
		                  height: visibleRect.height - CGFloat(top + bottom))
	}
}

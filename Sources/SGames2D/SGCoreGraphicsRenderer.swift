/***********************************************************************
*Name: SGCoreGraphicsRenderer
*Description: the SGRenderer over the CPU back buffer (CGBitmapContext).
*             begin() clears the whole buffer to the letterbox colour,
*             clips to the part the design occupies, clears that to the
*             scene colour and sets the design-to-screen transform; end()
*             hands the frame to the surface. Transforms are mirrored in an
*             SGRenderStack so cullRect is always the visible rectangle in
*             local space, exactly as the recording renderer computes it.
*             Frames of a texture are cropped and flipped once (the context
*             is y-down) and cached, so the hot loop is one draw per image.
*Author: Silvano Malfatti
************************************************************************/

import CoreGraphics
import CoreText
import Foundation

public final class SGCoreGraphicsRenderer: SGRenderer
{
	private let window: SGWindowManager
	private let stack = SGRenderStack()
	private var began = false

	public var interpolation = 1.0
	public var letterboxColor = SGColor.black

	//Contadores do quadro, para o overlay e os testes
	public private(set) var imageCalls = 0
	public private(set) var culledCalls = 0

	private struct FrameKey: Hashable
	{
		let texture: ObjectIdentifier
		let x: Int, y: Int, w: Int, h: Int
		//0 = sem tinta; senao 0xFFRRGGBB
		let tint: UInt32
	}

	private var frames: [FrameKey: CGImage] = [:]

	public init(window: SGWindowManager)
	{
		self.window = window
	}

	private var ctx: CGContext { return window.context }

	public var cullRect: CGRect { return stack.cull }

	// ---- quadro ---------------------------------------------------------------

	public func begin(viewport: SGViewport, clearColor: SGColor)
	{
		imageCalls = 0
		culledCalls = 0

		//saveGState + y-para-baixo + tarjas; o restoreGState fica no presentFrame
		window.clearBackBuffer(fill: letterboxColor.cgColor)

		let g = ctx
		g.saveGState()
		let screenVisible = viewport.screenVisibleRect
		g.clip(to: screenVisible)
		g.setFillColor(clearColor.cgColor)
		g.fill(screenVisible)
		g.concatenate(viewport.screenTransform)

		stack.reset(cull: viewport.visibleRect)
		began = true
	}

	public func end()
	{
		guard began else { return }

		//Push sem pop e erro da cena; fecha o que sobrou para o quadro sair inteiro
		while stack.depth > 0
		{
			pop()
		}

		ctx.restoreGState()
		began = false
		window.presentFrame()
	}

	// ---- pilha ----------------------------------------------------------------

	public func pushCamera(_ camera: SGCamera)
	{
		pushLocal(camera.transform(alpha: interpolation))
	}

	public func pushTransform(translation: SGVector2D, rotation: Double, scale: SGVector2D)
	{
		pushLocal(CGAffineTransform.compose(x: translation.x, y: translation.y, rotation: rotation,
		                                    scaleX: scale.x, scaleY: scale.y))
	}

	public func pushAffine(_ transform: CGAffineTransform)
	{
		pushLocal(transform)
	}

	private func pushLocal(_ local: CGAffineTransform)
	{
		ctx.saveGState()
		ctx.concatenate(local)
		stack.pushLocal(local)
	}

	public func pushClipRect(_ rect: CGRect)
	{
		ctx.saveGState()
		ctx.clip(to: rect)
		stack.pushClip(rect)
	}

	public func pushClipPolygon(_ points: [SGVector2D])
	{
		ctx.saveGState()

		if points.count >= 3
		{
			let path = CGMutablePath()
			path.move(to: points[0].cgPoint)
			for p in points.dropFirst() { path.addLine(to: p.cgPoint) }
			path.closeSubpath()
			ctx.addPath(path)
			ctx.clip()
		}

		stack.pushClip(CGRect.boundsOf(points))
	}

	public func pop()
	{
		guard stack.pop() != nil else { return }
		ctx.restoreGState()
	}

	// ---- imagens --------------------------------------------------------------

	private func isVisible(_ bounds: CGRect) -> Bool
	{
		let cull = stack.cull
		if cull.isUnbounded { return true }
		if bounds.intersects(cull) { return true }
		culledCalls += 1
		return false
	}

	//Quadro recortado e pre-invertido (o contexto e y-para-baixo)
	private func frame(_ texture: SGImage, _ source: CGRect, tint: SGColor? = nil) -> CGImage?
	{
		let key = FrameKey(texture: ObjectIdentifier(texture),
		                   x: Int(source.minX.rounded()), y: Int(source.minY.rounded()),
		                   w: Int(source.width.rounded()), h: Int(source.height.rounded()),
		                   tint: tint.map { $0.withAlpha(1).argb } ?? 0)
		if let cached = frames[key]
		{
			return cached
		}

		guard let crop = texture.frame(source) else { return nil }
		let upright = tint.map { SGCoreGraphicsRenderer.tinted(crop, $0) } ?? crop
		let flipped = SGImage.flippedVertically(upright)
		if tint != nil { forgetOldTints() }
		frames[key] = flipped
		return flipped
	}

	//Uma tinta que muda a cada quadro (um brilho que pulsa) faria o cache
	//crescer sem fim: passado o teto, os quadros tingidos saem
	private static let maxTinted = 256
	private var tintedCount = 0

	private func forgetOldTints()
	{
		tintedCount += 1
		if tintedCount <= SGCoreGraphicsRenderer.maxTinted { return }
		frames = frames.filter { $0.key.tint == 0 }
		tintedCount = 1
	}

	//A imagem com a cor de cada pixel multiplicada pela tinta, alpha intacto
	private static func tinted(_ image: CGImage, _ tint: SGColor) -> CGImage
	{
		let rect = CGRect(x: 0, y: 0, width: image.width, height: image.height)
		guard let g = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
		                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
		else
		{
			return image
		}
		g.draw(image, in: rect)
		g.setBlendMode(.multiply)
		g.setFillColor(tint.withAlpha(1).cgColor)
		g.fill(rect)
		g.setBlendMode(.destinationIn)
		g.draw(image, in: rect)
		return g.makeImage() ?? image
	}

	public func clearCache()
	{
		frames.removeAll()
		tintedCount = 0
	}

	public func drawImage(_ texture: SGImage, source: CGRect, position: SGVector2D, anchor: SGVector2D,
	                      scale: SGVector2D, rotation: Double, flipX: Bool, flipY: Bool, opacity: Double, tint: SGColor?)
	{
		let bounds = imageBounds(source: source, position: position, anchor: anchor, scale: scale, rotation: rotation)
		guard isVisible(bounds), let image = frame(texture, source, tint: tint) else { return }

		imageCalls += 1
		let opacity = opacity * (tint?.alpha ?? 1)
		let w = Double(source.width)
		let h = Double(source.height)
		let local = CGAffineTransform.compose(x: position.x, y: position.y, rotation: rotation,
		                                      scaleX: scale.x * (flipX ? -1 : 1),
		                                      scaleY: scale.y * (flipY ? -1 : 1))

		let g = ctx
		g.saveGState()
		g.concatenate(local)
		if opacity < 1 { g.setAlpha(CGFloat(max(0, opacity))) }
		g.interpolationQuality = interpolation(g.ctm, sourceSize: source.size, drawnSize: CGSize(width: w, height: h))
		g.draw(image, in: CGRect(x: -anchor.x * w, y: -anchor.y * h, width: w, height: h))
		g.restoreGState()
	}

	//O contexto e .none (pixel art nitida), mas REDUZIR sem filtro descarta
	//colunas de texel de forma irregular (moire nos tiles quando a escala
	//design -> tela e fracionaria): ao reduzir, filtra
	private func interpolation(_ ctm: CGAffineTransform, sourceSize: CGSize, drawnSize: CGSize) -> CGInterpolationQuality
	{
		let sx = hypot(ctm.a, ctm.b)
		let sy = hypot(ctm.c, ctm.d)
		let minifies = drawnSize.width * sx < sourceSize.width - 0.5 || drawnSize.height * sy < sourceSize.height - 0.5
		return minifies ? .medium : .none
	}

	public func drawImageRect(_ texture: SGImage, source: CGRect, destination: CGRect, opacity: Double)
	{
		guard isVisible(destination), let image = frame(texture, source) else { return }

		imageCalls += 1
		let g = ctx
		let rect = snapToDevicePixels(destination)
		let quality = interpolation(g.ctm, sourceSize: source.size, drawnSize: rect.size)
		if opacity < 1 || quality != .none
		{
			g.saveGState()
			if opacity < 1 { g.setAlpha(CGFloat(max(0, opacity))) }
			g.interpolationQuality = quality
			g.draw(image, in: rect)
			g.restoreGState()
		}
		else
		{
			g.draw(image, in: rect)
		}
	}

	//Tiles vizinhos compartilham a borda em unidades de design, mas com uma
	//escala fracionaria (design -> tela) cada borda cai no meio de um pixel e
	//o CoreGraphics suaviza as duas: uma costura escura entre eles. Arredondar
	//as bordas em pixels do dispositivo faz os vizinhos encaixarem. So vale
	//sem rotacao (matriz alinhada aos eixos); com rotacao a costura nao
	//existe do mesmo jeito e o encaixe deformaria o tile.
	private func snapToDevicePixels(_ rect: CGRect) -> CGRect
	{
		let g = ctx
		let m = g.ctm
		guard m.b == 0, m.c == 0 else { return rect }

		let device = g.convertToDeviceSpace(rect)
		let snapped = CGRect(x: device.minX.rounded(), y: device.minY.rounded(),
		                     width: device.maxX.rounded() - device.minX.rounded(),
		                     height: device.maxY.rounded() - device.minY.rounded())
		return g.convertToUserSpace(snapped)
	}

	public func drawImageParallelogram(_ texture: SGImage, source: CGRect, origin: SGVector2D,
	                                   edge: SGVector2D, rise: SGVector2D, opacity: Double)
	{
		let bounds = CGRect.boundsOf([origin, origin + edge, origin + rise, origin + edge + rise])
		guard isVisible(bounds), let image = frame(texture, source) else { return }

		imageCalls += 1
		let w = Double(source.width)
		let h = Double(source.height)
		let face = CGAffineTransform(a: CGFloat(edge.x / w), b: CGFloat(edge.y / w),
		                             c: CGFloat(rise.x / h), d: CGFloat(rise.y / h),
		                             tx: CGFloat(origin.x), ty: CGFloat(origin.y))

		let g = ctx
		g.saveGState()
		g.concatenate(face)
		if opacity < 1 { g.setAlpha(CGFloat(max(0, opacity))) }
		g.interpolationQuality = interpolation(g.ctm, sourceSize: source.size, drawnSize: CGSize(width: w, height: h))
		g.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
		g.restoreGState()
	}

	// ---- formas ---------------------------------------------------------------

	private func apply(_ paint: SGPaint, _ path: CGPath)
	{
		let g = ctx
		g.saveGState()
		g.addPath(path)
		if paint.filled
		{
			g.setFillColor(paint.color.cgColor)
			g.fillPath()
		}
		else
		{
			g.setStrokeColor(paint.color.cgColor)
			g.setLineWidth(CGFloat(paint.strokeWidth))
			g.strokePath()
		}
		g.restoreGState()
	}

	public func drawRect(_ rect: CGRect, _ paint: SGPaint)
	{
		guard isVisible(rect) else { return }
		apply(paint, CGPath(rect: rect, transform: nil))
	}

	public func drawCircle(center: SGVector2D, radius: Double, _ paint: SGPaint)
	{
		let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
		guard isVisible(rect) else { return }
		apply(paint, CGPath(ellipseIn: rect, transform: nil))
	}

	public func drawLine(from: SGVector2D, to: SGVector2D, _ paint: SGPaint)
	{
		guard isVisible(CGRect.boundsOf([from, to]).insetBy(dx: -paint.strokeWidth, dy: -paint.strokeWidth)) else { return }
		let path = CGMutablePath()
		path.move(to: from.cgPoint)
		path.addLine(to: to.cgPoint)
		apply(SGPaint(color: paint.color, filled: false, strokeWidth: paint.strokeWidth), path)
	}

	public func drawPolygon(_ points: [SGVector2D], _ paint: SGPaint)
	{
		guard points.count >= 2, isVisible(CGRect.boundsOf(points)) else { return }
		let path = CGMutablePath()
		path.move(to: points[0].cgPoint)
		for p in points.dropFirst() { path.addLine(to: p.cgPoint) }
		path.closeSubpath()
		apply(paint, path)
	}

	// ---- texto ----------------------------------------------------------------

	public func drawText(_ text: String, at position: SGVector2D, style: SGTextStyle)
	{
		if text.isEmpty { return }

		let metrics = SGText.measure(text, style: style)
		let dx: Double
		switch style.align
		{
		case .left: dx = 0
		case .center: dx = -metrics.width / 2
		case .right: dx = -metrics.width
		}

		let box = CGRect(x: position.x + dx, y: position.y, width: metrics.width,
		                 height: metrics.ascent + metrics.descent)
		guard isVisible(box) else { return }

		let line = SGText.line(text, style: style)
		let g = ctx
		g.saveGState()
		g.textMatrix = .identity
		//A linha de base fica a "ascent" abaixo do topo pedido; o contexto e
		//y-para-baixo, entao os glifos sao invertidos localmente
		g.translateBy(x: CGFloat(position.x + dx), y: CGFloat(position.y + metrics.ascent))
		g.scaleBy(x: 1, y: -1)
		g.textPosition = .zero
		CTLineDraw(line, g)
		g.restoreGState()
	}

	public func measureText(_ text: String, style: SGTextStyle) -> SGVector2D
	{
		let m = SGText.measure(text, style: style)
		return SGVector2D(m.width, m.ascent + m.descent)
	}
}

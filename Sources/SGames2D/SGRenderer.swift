/***********************************************************************
*Name: SGRenderer
*Description: everything a scene may draw, and nothing about how. The
*             engine wraps a frame in begin/end, pushes the camera for the
*             world and pops it for the HUD (design space). Transforms and
*             clips nest with push/pop; cullRect is the visible rectangle
*             in the CURRENT local space, so a sprite or a tile layer can
*             skip what is off screen. Two implementations: the
*             CoreGraphics back buffer (SGCoreGraphicsRenderer) and the
*             recording renderer of the testing library, which writes the
*             same draw lists the Dart engine writes.
*Author: Silvano Malfatti
************************************************************************/

import CoreGraphics
import Foundation

public protocol SGRenderer: AnyObject
{
	//Fracao do passo ja acumulada, para interpolar entre dois passos (Fase 4)
	var interpolation: Double { get set }

	func begin(viewport: SGViewport, clearColor: SGColor)
	func end()

	func pushCamera(_ camera: SGCamera)
	func pushTransform(translation: SGVector2D, rotation: Double, scale: SGVector2D)
	func pushAffine(_ transform: CGAffineTransform)
	func pushClipRect(_ rect: CGRect)
	func pushClipPolygon(_ points: [SGVector2D])
	func pop()

	var cullRect: CGRect { get }

	//Um quadro (source) da textura, ancorado em position (anchor em fracao
	//do quadro), escalado, girado, espelhado e com opacidade; tint multiplica
	//a cor de cada pixel (o alpha dele conta como mais opacidade)
	func drawImage(_ texture: SGImage, source: CGRect, position: SGVector2D, anchor: SGVector2D,
	               scale: SGVector2D, rotation: Double, flipX: Bool, flipY: Bool, opacity: Double, tint: SGColor?)

	//Um quadro esticado num retangulo (tiles)
	func drawImageRect(_ texture: SGImage, source: CGRect, destination: CGRect, opacity: Double)

	//Um quadro deformado num paralelogramo: origin + edge (lado) + rise (subida)
	func drawImageParallelogram(_ texture: SGImage, source: CGRect, origin: SGVector2D,
	                            edge: SGVector2D, rise: SGVector2D, opacity: Double)

	func drawRect(_ rect: CGRect, _ paint: SGPaint)
	func drawCircle(center: SGVector2D, radius: Double, _ paint: SGPaint)
	func drawLine(from: SGVector2D, to: SGVector2D, _ paint: SGPaint)
	func drawPolygon(_ points: [SGVector2D], _ paint: SGPaint)

	//O texto com o canto superior esquerdo (ou centro/direita, pelo align)
	//em position; a altura da linha e ascent + descent da fonte
	func drawText(_ text: String, at position: SGVector2D, style: SGTextStyle)
	func measureText(_ text: String, style: SGTextStyle) -> SGVector2D
}

//Valores padrao dos parametros, que um protocolo nao pode declarar
extension SGRenderer
{
	public func pushTransform(translation: SGVector2D = .zero, rotation: Double = 0, scale: SGVector2D = .one)
	{
		pushTransform(translation: translation, rotation: rotation, scale: scale)
	}

	public func drawImage(_ texture: SGImage, source: CGRect, position: SGVector2D, anchor: SGVector2D = .half,
	                      scale: SGVector2D = .one, rotation: Double = 0, flipX: Bool = false,
	                      flipY: Bool = false, opacity: Double = 1, tint: SGColor? = nil)
	{
		drawImage(texture, source: source, position: position, anchor: anchor, scale: scale,
		          rotation: rotation, flipX: flipX, flipY: flipY, opacity: opacity, tint: tint)
	}

	public func drawImageRect(_ texture: SGImage, source: CGRect, destination: CGRect, opacity: Double = 1)
	{
		drawImageRect(texture, source: source, destination: destination, opacity: opacity)
	}

	public func drawImageParallelogram(_ texture: SGImage, source: CGRect, origin: SGVector2D,
	                                   edge: SGVector2D, rise: SGVector2D, opacity: Double = 1)
	{
		drawImageParallelogram(texture, source: source, origin: origin, edge: edge, rise: rise, opacity: opacity)
	}

	//A caixa local de um drawImage, para o culling (mesma conta nos dois renderers)
	public func imageBounds(source: CGRect, position: SGVector2D, anchor: SGVector2D,
	                        scale: SGVector2D, rotation: Double) -> CGRect
	{
		let local = CGAffineTransform.compose(x: position.x, y: position.y, rotation: rotation,
		                                      scaleX: scale.x, scaleY: scale.y)
		let box = CGRect(x: -anchor.x * Double(source.width), y: -anchor.y * Double(source.height),
		                 width: source.width, height: source.height)
		return local.boundsOf(box)
	}
}

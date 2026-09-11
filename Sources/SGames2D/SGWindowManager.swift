/***********************************************************************
*Name: SGWindowManager
*Description: owns the back buffer and produces each finished frame. Platform
*             neutral: it knows nothing about NSWindow/UIWindow. A render
*             surface (SGRenderSurface) receives the finished frame and puts it
*             on screen; each platform provides its own in SGSurface+<os>.swift.
*Author: Silvano Malfatti
*Date: 01/05/20
************************************************************************/

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// A superficie de exibicao: a camada/janela de cada plataforma recebe o quadro
// pronto e o mostra. Definida aqui para o motor nao depender de AppKit/UIKit.
public protocol SGRenderSurface: AnyObject
{
	func present(_ image: CGImage)
}

// Double buffering manual, como no Java: um contexto de bitmap fora da tela e o
// back buffer; tudo desenha nele e o presentFrame publica o snapshot na
// superficie. A area de desenho e width x height; o contexto trabalha em
// y-para-baixo (origem no topo, como o Java2D) durante o quadro.
public final class SGWindowManager
{
	//Class attributes
	public private(set) var width: Int
	public private(set) var height: Int
	public let offscreen: Bool

	//O back buffer e seu contexto, publicado como engine.graphics. Trocado
	//quando a resolucao muda, entao e var.
	public private(set) var context: CGContext

	//A superficie de cada plataforma (UIView). O motor so fala com o protocolo;
	//o host concreto e ligado pelo view controller, que tambem liga a entrada
	//(touchScreen) diretamente na superficie.
	public weak var surface: SGRenderSurface?

	//Ultimo quadro pronto (lido pelos testes e pelo savePNG)
	private var latestImage: CGImage?

	//Resolucao pedida pela superficie e ainda nao aplicada: o back buffer so e
	//trocado no inicio do quadro, nunca no meio de um
	private var pendingSize: (width: Int, height: Int)?

	/***********************************************************
	*Name: SGWindowManager
	*Description: constructor. In offscreen mode no surface is needed; only the
	*             back buffer exists (used by the headless figure dump).
	*Parameters: Int, Int, Bool
	*Return: None
	************************************************************/
	public init(width: Int, height: Int, offscreen: Bool)
	{
		self.width = width
		self.height = height
		self.offscreen = offscreen
		context = SGWindowManager.makeContext(width, height)
	}

	private static func makeContext(_ width: Int, _ height: Int) -> CGContext
	{
		let colorSpace = CGColorSpaceCreateDeviceRGB()
		guard let ctx = CGContext(
			data: nil,
			width: max(1, width),
			height: max(1, height),
			bitsPerComponent: 8,
			bytesPerRow: 0,
			space: colorSpace,
			bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
		else
		{
			fatalError("SGWindowManager: nao foi possivel criar o back buffer")
		}

		ctx.interpolationQuality = .none  //pixel art nitido, sem borrar
		return ctx
	}

	public func getResolutionWidth() -> Int { return width }
	public func getResolutionHeight() -> Int { return height }

	/***********************************************************
	*Name: setResolution
	*Description: rebuilds the back buffer at a new size. Call at setup, before
	*             the loop starts drawing, mirroring the Java engine.
	*Parameters: Int, Int
	*Return: none
	************************************************************/
	public func setResolution(_ width: Int, _ height: Int)
	{
		self.width = width
		self.height = height
		context = SGWindowManager.makeContext(width, height)
	}

	/***********************************************************
	*Name: requestResolution
	*Description: asks for a new back buffer size (the surface reporting its
	*             own size on layout). The swap itself happens in
	*             applyPendingResolution, at the start of the next frame, so
	*             a scene never sees the size change in the middle of a frame.
	*Parameters: Int, Int
	*Return: none
	************************************************************/
	public func requestResolution(_ width: Int, _ height: Int)
	{
		pendingSize = (width, height)
	}

	/***********************************************************
	*Name: applyPendingResolution
	*Description: applies a pending size change. Called by the loop at the start
	*             of the frame, so the scene always sees a stable resolution
	*             while it runs.
	*Parameters: none
	*Return: Bool (true when the back buffer was actually rebuilt)
	************************************************************/
	@discardableResult
	public func applyPendingResolution() -> Bool
	{
		let pending = pendingSize
		pendingSize = nil

		guard let size = pending, size.width > 0, size.height > 0,
		      size.width != width || size.height != height
		else
		{
			return false
		}

		setResolution(size.width, size.height)
		return true
	}

	/***********************************************************
	*Name: clearBackBuffer
	*Description: start a frame: fill the whole buffer (the letterbox colour;
	*             the renderer clears the design area itself) and set the
	*             y-down coordinate system. Balanced by presentFrame's
	*             restore, so the transform never accumulates across frames.
	*Parameters: CGColor
	*Return: none
	************************************************************/
	public func clearBackBuffer(fill: CGColor)
	{
		context.saveGState()
		context.setFillColor(fill)
		context.fill(CGRect(x: 0, y: 0, width: width, height: height))

		//y-para-baixo: origem no topo, como o Java2D
		context.translateBy(x: 0, y: CGFloat(height))
		context.scaleBy(x: 1, y: -1)
	}

	/***********************************************************
	*Name: presentFrame
	*Description: finish the frame: snapshot the back buffer, undo the y-down
	*             transform and hand the image to the surface for display.
	*Parameters: none
	*Return: none
	************************************************************/
	public func presentFrame()
	{
		let snapshot = context.makeImage()
		context.restoreGState()
		latestImage = snapshot

		if offscreen
		{
			return
		}

		//O motor roda na thread principal (CADisplayLink), a mesma da
		//superficie: entrega direta, sem despacho
		if let snapshot = snapshot
		{
			surface?.present(snapshot)
		}
	}

	/***********************************************************
	*Name: currentImage
	*Description: latest finished frame, read by the surface
	*Parameters: none
	*Return: CGImage?
	************************************************************/
	public func currentImage() -> CGImage?
	{
		return latestImage
	}

	/***********************************************************
	*Name: savePNG
	*Description: write the latest frame to a PNG file. Used by the headless
	*             render, in the spirit of the engine's own FigureMaker.
	*Parameters: URL
	*Return: Bool
	************************************************************/
	@discardableResult
	public func savePNG(to url: URL) -> Bool
	{
		guard let image = currentImage() else { return false }
		return SGWindowManager.writePNG(image, to: url)
	}

	public static func writePNG(_ image: CGImage, to url: URL) -> Bool
	{
		guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else
		{
			return false
		}

		CGImageDestinationAddImage(dest, image, nil)
		return CGImageDestinationFinalize(dest)
	}
}

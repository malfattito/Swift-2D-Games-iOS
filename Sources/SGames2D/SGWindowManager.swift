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
import CoreText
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
	public var backgroundColor: CGColor = CGColor(red: 0, green: 0, blue: 0, alpha: 1)

	//A superficie de cada plataforma (UIView). O motor so fala com o protocolo;
	//o host concreto e ligado pelo view controller, que tambem liga a entrada
	//(touchScreen) diretamente na superficie.
	public weak var surface: SGRenderSurface?

	//Ultimo quadro pronto, entregue pela thread do jogo e lido na thread principal
	private var latestImage: CGImage?
	private let imageLock = NSLock()

	//Fontes do drawString cacheadas por (nome, tamanho): CTFontCreateWithName por
	//chamada aloca a cada quadro no HUD. So a thread do laco chama drawString.
	private var fontCache: [String: CTFont] = [:]

	//Resolucao pedida pela superficie (thread principal) e ainda nao aplicada. O
	//back buffer so pode ser trocado pela thread do laco, entre dois quadros.
	private var pendingSize: (width: Int, height: Int)?
	private let sizeLock = NSLock()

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

	public func setBackgroundColor(_ color: CGColor)
	{
		backgroundColor = color
	}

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
	*Description: asks for a new back buffer size from another thread (the
	*             surface, on the main thread, reporting its own size). The swap
	*             itself happens in applyPendingResolution, between two frames,
	*             because the loop thread draws into the context.
	*Parameters: Int, Int
	*Return: none
	************************************************************/
	public func requestResolution(_ width: Int, _ height: Int)
	{
		sizeLock.lock()
		pendingSize = (width, height)
		sizeLock.unlock()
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
		sizeLock.lock()
		let pending = pendingSize
		pendingSize = nil
		sizeLock.unlock()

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
	*Description: start a frame: fill the background and set the y-down
	*             coordinate system. Balanced by presentFrame's restore, so
	*             the transform never accumulates across frames.
	*Parameters: none
	*Return: none
	************************************************************/
	public func clearBackBuffer()
	{
		context.saveGState()
		context.setFillColor(backgroundColor)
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

		imageLock.lock()
		latestImage = snapshot
		imageLock.unlock()

		if offscreen
		{
			return
		}

		//A superficie so publica na thread principal
		if let snapshot = snapshot
		{
			DispatchQueue.main.async { [weak self] in
				self?.surface?.present(snapshot)
			}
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
		imageLock.lock()
		let image = latestImage
		imageLock.unlock()
		return image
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
		guard let image = currentImage(),
		      let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
		else
		{
			return false
		}

		CGImageDestinationAddImage(dest, image, nil)
		return CGImageDestinationFinalize(dest)
	}

	private func cachedFont(_ name: String, _ size: CGFloat) -> CTFont
	{
		let key = "\(name)\(size)"
		if let font = fontCache[key]
		{
			return font
		}

		let font = CTFontCreateWithName(name as CFString, size, nil)
		fontCache[key] = font
		return font
	}

	/***********************************************************
	*Name: drawString
	*Description: draws a line of text into the back buffer, with y as the
	*             baseline (like Java2D's drawString). The context is y-down,
	*             so the glyphs are flipped locally so they are not mirrored.
	*Parameters: String, Double, Double, CGFloat, CGColor, Bool
	*Return: none
	************************************************************/
	public func drawString(_ text: String, _ x: Double, _ y: Double, size: CGFloat, color: CGColor, bold: Bool = true)
	{
		let fontName = bold ? "Helvetica-Bold" : "Helvetica"
		let font = cachedFont(fontName, size)
		let attributes: [NSAttributedString.Key: Any] = [
			.init(kCTFontAttributeName as String): font,
			.init(kCTForegroundColorAttributeName as String): color
		]
		let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))

		context.saveGState()
		context.textMatrix = .identity
		context.translateBy(x: CGFloat(x), y: CGFloat(y))
		context.scaleBy(x: 1, y: -1)
		context.textPosition = .zero
		CTLineDraw(line, context)
		context.restoreGState()
	}

	/***********************************************************
	*Name: stringWidth
	*Description: width in pixels the same text would occupy in drawString. Lets
	*             a scene centre a message without assuming a fixed resolution.
	*Parameters: String, CGFloat, Bool
	*Return: Double
	************************************************************/
	public func stringWidth(_ text: String, size: CGFloat, bold: Bool = true) -> Double
	{
		let font = cachedFont(bold ? "Helvetica-Bold" : "Helvetica", size)
		let attributes: [NSAttributedString.Key: Any] = [
			.init(kCTFontAttributeName as String): font
		]
		let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))

		return CTLineGetTypographicBounds(line, nil, nil, nil)
	}
}

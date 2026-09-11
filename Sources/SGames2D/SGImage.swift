/***********************************************************************
*Name: SGImage
*Description: wraps a bitmap image loaded from disk
*Author: Silvano Malfatti
*Date: 01/05/20
************************************************************************/

import CoreGraphics
import Foundation
import ImageIO

public final class SGImage
{
	//Class attributes
	public let cgImage: CGImage
	public let imageWidth: Int
	public let imageHeight: Int
	//Nome da textura nas listas de desenho (o nome do arquivo)
	public let id: String

	/***********************************************************
	*Name: SGImage
	*Description: loads a CGImage from a file URL. Throws if the file is
	*             missing or not a decodable image, mirroring the Java engine
	*             that fails at load time rather than as an NPE later.
	*Parameters: URL
	*Return: SGImage?
	************************************************************/
	//Envelopa uma imagem ja pronta (o placeholder de asset ausente, por exemplo)
	public init(cgImage: CGImage, id: String = "image")
	{
		self.cgImage = cgImage
		self.id = id
		imageWidth = cgImage.width
		imageHeight = cgImage.height
	}

	public init?(url: URL)
	{
		guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
		      let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
		else
		{
			return nil
		}

		cgImage = image
		id = url.lastPathComponent
		imageWidth = image.width
		imageHeight = image.height
	}

	//Retangulo de um quadro numa grade lines x columns
	public func frameRect(index: Int, lines: Int, columns: Int) -> CGRect
	{
		let count = max(1, lines * columns)
		let i = min(max(0, index), count - 1)
		let w = imageWidth / max(1, columns)
		let h = imageHeight / max(1, lines)
		return CGRect(x: (i % max(1, columns)) * w, y: (i / max(1, columns)) * h, width: w, height: h)
	}

	/***********************************************************
	*Name: getImageWidth / getImageHeight
	*Description: dimension getters, mirroring the Java API
	************************************************************/
	public func getImageWidth() -> Int { return imageWidth }
	public func getImageHeight() -> Int { return imageHeight }

	/***********************************************************
	*Name: frame
	*Description: crops one frame out of the sheet. The rect is in the
	*             image coordinate space with the origin at the top-left,
	*             the same convention JGSprite.drawFrame used.
	*Parameters: CGRect
	*Return: CGImage?
	************************************************************/
	public func frame(_ rect: CGRect) -> CGImage?
	{
		return cgImage.cropping(to: rect)
	}

	/***********************************************************
	*Name: flippedVertically
	*Description: returns a vertically mirrored copy of a CGImage, made once at
	*             load time. The back buffer is y-down, so a tile/frame drawn
	*             straight would come out upside down; pre-flipping it here lets
	*             the hot draw loop place it with a single g.draw, dropping the
	*             per-tile saveGState/translate/scale/restore.
	*Parameters: CGImage
	*Return: CGImage
	************************************************************/
	public static func flippedVertically(_ image: CGImage) -> CGImage
	{
		let width = image.width
		let height = image.height

		guard width > 0, height > 0,
		      let ctx = CGContext(
			data: nil,
			width: width,
			height: height,
			bitsPerComponent: 8,
			bytesPerRow: 0,
			space: CGColorSpaceCreateDeviceRGB(),
			bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
		else
		{
			return image
		}

		ctx.interpolationQuality = .none
		ctx.translateBy(x: 0, y: CGFloat(height))
		ctx.scaleBy(x: 1, y: -1)
		ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
		return ctx.makeImage() ?? image
	}

	/***********************************************************
	*Name: readRGBA
	*Description: renders the image into a tightly packed RGBA8 buffer with
	*             row 0 at the TOP, so pixel (x, y) is at (y * width + x) * 4,
	*             matching the top-left origin the Java engine used with
	*             BufferedImage.getRGB(x, y). Used to build a layer from an
	*             indexed color bitmap.
	*Parameters: none
	*Return: [UInt8]? (r, g, b, a per pixel)
	************************************************************/
	public func readRGBA() -> [UInt8]?
	{
		let bytesPerRow = imageWidth * 4
		var buffer = [UInt8](repeating: 0, count: bytesPerRow * imageHeight)
		let colorSpace = CGColorSpaceCreateDeviceRGB()

		let ok: Bool = buffer.withUnsafeMutableBytes { raw -> Bool in
			guard let ctx = CGContext(
				data: raw.baseAddress,
				width: imageWidth,
				height: imageHeight,
				bitsPerComponent: 8,
				bytesPerRow: bytesPerRow,
				space: colorSpace,
				bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
			else
			{
				return false
			}

			//Desenha sem inverter o eixo: para um CGBitmapContext deste tipo a
			//linha 0 da memoria ja e o topo da imagem, entao o pixel (x, y) cai em
			//(y * width + x) * 4 com y=0 no topo, como o getRGB(x, y) do Java. Um
			//flip aqui espelharia o mapa verticalmente (ilhas montadas de cabeca
			//para baixo).
			ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: imageWidth, height: imageHeight))
			return true
		}

		return ok ? buffer : nil
	}
}

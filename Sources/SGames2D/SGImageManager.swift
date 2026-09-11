/***********************************************************************
*Name: SGImageManager
*Description: caches loaded images by URL
*Author: Silvano Malfatti
*Date: 01/05/20
************************************************************************/

import CoreGraphics
import Foundation

// O JGImageManager do Java contava referencias na mao para liberar os pixels
// quando o ultimo dono soltava. Em Swift isso e o ARC da linguagem: o cache
// guarda a imagem enquanto alguem a referencia, e nao ha free() manual. Mantido
// so o cache por URL para que o mesmo arquivo carregue uma unica vez.
public enum SGImageManager
{
	private static var cache: [URL: SGImage] = [:]

	/***********************************************************
	*Name: loadImage
	*Description: returns the cached image for a URL, loading it once
	*Parameters: URL
	*Return: SGImage?
	************************************************************/
	public static func loadImage(_ url: URL) -> SGImage?
	{
		if let cached = cache[url]
		{
			return cached
		}

		guard let image = SGImage(url: url) else
		{
			return nil
		}

		cache[url] = image
		return image
	}

	/***********************************************************
	*Name: free
	*Description: drop the whole cache (called on engine teardown)
	*Parameters: none
	*Return: none
	************************************************************/
	public static func free()
	{
		cache.removeAll()
	}

	//Ja carregada? (a pre-carga so decodifica o que falta)
	public static func cached(_ url: URL) -> SGImage?
	{
		return cache[url]
	}

	//Entrega de uma imagem decodificada fora da thread principal
	public static func store(_ image: SGImage, for url: URL)
	{
		cache[url] = image
	}

	/***********************************************************
	*Name: loadImageOrPlaceholder
	*Description: like loadImage, but a missing or unreadable file yields a
	*             magenta/black checkerboard of the given size and an error in
	*             the log, instead of a crash. Asset problems become visible on
	*             screen and the game keeps running.
	*Parameters: URL, Int, Int
	*Return: SGImage
	************************************************************/
	public static func loadImageOrPlaceholder(_ url: URL, width: Int, height: Int) -> SGImage
	{
		if let image = loadImage(url)
		{
			return image
		}

		SGLog.error("SGImageManager: nao foi possivel carregar \(url.path); usando placeholder \(width)x\(height)")
		return placeholder(width: width, height: height)
	}

	/***********************************************************
	*Name: placeholder
	*Description: builds the magenta/black checkerboard used for missing
	*             assets (8 px squares, top-left square magenta).
	*Parameters: Int, Int
	*Return: SGImage
	************************************************************/
	public static func placeholder(width: Int, height: Int, id: String = "placeholder") -> SGImage
	{
		let w = max(1, width)
		let h = max(1, height)
		let square = 8

		let ctx = CGContext(
			data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
			space: CGColorSpaceCreateDeviceRGB(),
			bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)

		guard let g = ctx else
		{
			//Sem contexto nao ha como desenhar; devolve 1x1 vazio via tabela
			var pixel: [UInt8] = [255, 0, 255, 255]
			let data = Data(bytes: &pixel, count: 4)
			let provider = CGDataProvider(data: data as CFData)!
			let img = CGImage(width: 1, height: 1, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 4,
			                  space: CGColorSpaceCreateDeviceRGB(),
			                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
			                  provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
			return SGImage(cgImage: img, id: id)
		}

		let magenta = CGColor(red: 1, green: 0, blue: 1, alpha: 1)
		let black = CGColor(red: 0, green: 0, blue: 0, alpha: 1)

		var y = 0
		while y < h
		{
			var x = 0
			while x < w
			{
				let even = ((x / square) + (y / square)) % 2 == 0
				g.setFillColor(even ? magenta : black)
				g.fill(CGRect(x: x, y: y, width: square, height: square))
				x += square
			}
			y += square
		}

		return SGImage(cgImage: g.makeImage()!, id: id)
	}
}

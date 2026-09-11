/***********************************************************************
*Name: SGAssetService / SGImageAssetService
*Description: textures behind a service: loaded once per URL, counted per
*             reference (a scene retains its preload manifest on enter and
*             releases it on exit), decoded off the main thread by preload,
*             and purged only when nobody holds them (purgeUnreferenced, on
*             a memory warning). A missing file yields the magenta
*             checkerboard and a log line. SGImageManager stays as a static
*             facade over the default instance for the Java-era call sites.
*Author: Silvano Malfatti
************************************************************************/

import CoreGraphics
import Foundation

public protocol SGAssetService: AnyObject
{
	//Carrega (ou devolve do cache) e conta uma referencia
	func loadTexture(_ url: URL) -> SGImage?
	//Como loadTexture, mas um arquivo ausente vira placeholder
	func loadTextureOrPlaceholder(_ url: URL, width: Int, height: Int) -> SGImage
	//So o cache, sem contar referencia
	func texture(_ url: URL) -> SGImage?
	//Decodifica fora da thread principal o que ainda nao esta no cache
	func preload(_ urls: [URL], progress: ((Int, Int) -> Void)?, completion: @escaping () -> Void)
	func retain(_ url: URL)
	func release(_ url: URL)
	func referenceCount(_ url: URL) -> Int
	//Descarta o que ninguem referencia (aviso de memoria)
	func purgeUnreferenced()
	func clear()
}

public final class SGImageAssetService: SGAssetService
{
	public static let `default` = SGImageAssetService()

	private var cache: [URL: SGImage] = [:]
	private var counts: [URL: Int] = [:]
	private var inFlight: Set<URL> = []

	public init() {}

	public var cachedCount: Int { return cache.count }

	public func texture(_ url: URL) -> SGImage?
	{
		return cache[url]
	}

	public func loadTexture(_ url: URL) -> SGImage?
	{
		if let cached = cache[url]
		{
			counts[url, default: 0] += 1
			return cached
		}
		guard let image = SGImage(url: url) else { return nil }
		cache[url] = image
		counts[url] = 1
		return image
	}

	public func loadTextureOrPlaceholder(_ url: URL, width: Int, height: Int) -> SGImage
	{
		if let image = loadTexture(url) { return image }
		SGLog.error("SGAssetService: nao foi possivel carregar \(url.path); usando placeholder \(width)x\(height)")
		return SGImageAssetService.placeholder(width: width, height: height)
	}

	public func preload(_ urls: [URL], progress: ((Int, Int) -> Void)?, completion: @escaping () -> Void)
	{
		let missing = urls.filter { cache[$0] == nil && !inFlight.contains($0) }
		let total = missing.count
		guard total > 0 else
		{
			completion()
			return
		}

		var loaded = 0
		let group = DispatchGroup()
		for url in missing
		{
			inFlight.insert(url)
			group.enter()
			DispatchQueue.global(qos: .userInitiated).async
			{
				let image = SGImage(url: url)
				DispatchQueue.main.async
				{
					self.inFlight.remove(url)
					if let image = image, self.cache[url] == nil
					{
						self.cache[url] = image
						self.counts[url] = self.counts[url] ?? 0
					}
					loaded += 1
					progress?(loaded, total)
					group.leave()
				}
			}
		}
		group.notify(queue: .main, execute: completion)
	}

	public func retain(_ url: URL)
	{
		counts[url, default: 0] += 1
	}

	public func release(_ url: URL)
	{
		guard let count = counts[url] else { return }
		counts[url] = max(0, count - 1)
	}

	public func referenceCount(_ url: URL) -> Int
	{
		return counts[url] ?? 0
	}

	public func purgeUnreferenced()
	{
		for (url, count) in counts where count <= 0
		{
			cache[url] = nil
			counts[url] = nil
		}
	}

	public func clear()
	{
		cache.removeAll()
		counts.removeAll()
	}

	//Entrega de uma imagem ja decodificada (a fachada antiga usa)
	public func store(_ image: SGImage, for url: URL)
	{
		cache[url] = image
		counts[url] = counts[url] ?? 0
	}

	/***********************************************************
	*Name: placeholder
	*Description: the magenta/black checkerboard used for missing assets
	*             (8 px squares, top-left square magenta).
	*Parameters: Int, Int, String
	*Return: SGImage
	************************************************************/
	public static func placeholder(width: Int, height: Int, id: String = "placeholder") -> SGImage
	{
		let w = max(1, width)
		let h = max(1, height)
		let square = 8

		guard let g = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
		                        space: CGColorSpaceCreateDeviceRGB(),
		                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
		      let drawn = { () -> CGImage? in
		      	let magenta = SGColor.magenta.cgColor
		      	let black = SGColor.black.cgColor
		      	//Coordenadas de IMAGEM (y para baixo): o quadrado magenta fica no
		      	//canto superior esquerdo de verdade
		      	g.translateBy(x: 0, y: CGFloat(h))
		      	g.scaleBy(x: 1, y: -1)
		      	var y = 0
		      	while y < h
		      	{
		      		var x = 0
		      		while x < w
		      		{
		      			g.setFillColor(((x / square) + (y / square)) % 2 == 0 ? magenta : black)
		      			g.fill(CGRect(x: x, y: y, width: square, height: square))
		      			x += square
		      		}
		      		y += square
		      	}
		      	return g.makeImage()
		      }()
		else
		{
			//Sem contexto: um unico pixel magenta
			var pixel: [UInt8] = [255, 0, 255, 255]
			let data = Data(bytes: &pixel, count: 4)
			let provider = CGDataProvider(data: data as CFData)!
			let img = CGImage(width: 1, height: 1, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 4,
			                  space: CGColorSpaceCreateDeviceRGB(),
			                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
			                  provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
			return SGImage(cgImage: img, id: id)
		}

		return SGImage(cgImage: drawn, id: id)
	}
}

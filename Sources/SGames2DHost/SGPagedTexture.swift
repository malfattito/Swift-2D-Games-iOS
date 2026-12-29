/***********************************************************************
*Name: SGPagedTexture
*Description: one image on the GPU, whatever its size. A GPU refuses a
*             texture past 16384 pixels a side (8192 on the oldest), and a
*             sheet that holds a whole city goes past that; such an image is
*             cut into pages, each uploaded the first time something on it is
*             drawn. Whoever draws asks for the pieces of a source rectangle:
*             one, almost always, and more only when it crosses a cut. Pages
*             carry one pixel of their neighbours all around, so linear
*             sampling shows no seam.
*Author: Silvano Malfatti
************************************************************************/

import CoreGraphics
import Foundation
import Metal
import SGames2D

final class SGPagedTexture
{
	//Um pedaco do pedido: `part` nos pixels da imagem e `uv` na pagina
	struct Piece
	{
		let texture: MTLTexture
		let part: CGRect
		let uv: CGRect
	}

	static let border = 1

	private let image: CGImage
	private let upload: (CGImage) -> MTLTexture?
	private let width: Int
	private let height: Int
	//Passo entre paginas; a imagem que cabe inteira e uma pagina so
	private let stepX: Int
	private let stepY: Int
	private let columns: Int
	private var pages: [Int: MTLTexture] = [:]

	init(_ image: CGImage, limit: Int, upload: @escaping (CGImage) -> MTLTexture?)
	{
		self.image = image
		self.upload = upload
		width = image.width
		height = image.height
		let inner = max(1, limit - 2 * SGPagedTexture.border)
		stepX = width <= limit ? max(1, width) : inner
		stepY = height <= limit ? max(1, height) : inner
		columns = (width + stepX - 1) / stepX
	}

	static func limit(of device: MTLDevice) -> Int
	{
		return device.supportsFamily(.apple3) || device.supportsFamily(.mac2) ? 16384 : 8192
	}

	var isPaged: Bool { return width > stepX || height > stepY }
	var loadedPages: Int { return pages.count }

	private func region(_ column: Int, _ row: Int) -> CGRect
	{
		let core = CGRect(x: column * stepX, y: row * stepY, width: stepX, height: stepY)
		let edge = -CGFloat(SGPagedTexture.border)
		return core.insetBy(dx: edge, dy: edge).intersection(CGRect(x: 0, y: 0, width: width, height: height))
	}

	private func page(_ column: Int, _ row: Int) -> MTLTexture?
	{
		let key = row * columns + column
		if let cached = pages[key] { return cached }
		let cut = isPaged ? image.cropping(to: region(column, row)) : image
		guard let cut = cut, let texture = upload(cut) else { return nil }
		pages[key] = texture
		return texture
	}

	/***********************************************************
	*Name: forEachPiece
	*Description: the pieces that together cover `source`, in image pixels.
	*Parameters: CGRect, (Piece) -> Void
	*Return: none
	************************************************************/
	func forEachPiece(_ source: CGRect, _ body: (Piece) -> Void)
	{
		guard isPaged else
		{
			guard let texture = page(0, 0) else { return }
			let w = CGFloat(width), h = CGFloat(height)
			body(Piece(texture: texture, part: source,
			           uv: CGRect(x: source.minX / w, y: source.minY / h, width: source.width / w, height: source.height / h)))
			return
		}

		let inside = source.intersection(CGRect(x: 0, y: 0, width: width, height: height))
		guard inside.width > 0, inside.height > 0 else { return }
		let firstColumn = Int(inside.minX) / stepX, lastColumn = (Int(inside.maxX.rounded(.up)) - 1) / stepX
		let firstRow = Int(inside.minY) / stepY, lastRow = (Int(inside.maxY.rounded(.up)) - 1) / stepY
		for row in firstRow ... lastRow
		{
			for column in firstColumn ... lastColumn
			{
				let part = inside.intersection(CGRect(x: column * stepX, y: row * stepY, width: stepX, height: stepY))
				guard part.width > 0, part.height > 0, let texture = page(column, row) else { continue }
				let area = region(column, row)
				body(Piece(texture: texture, part: part,
				           uv: CGRect(x: (part.minX - area.minX) / area.width, y: (part.minY - area.minY) / area.height,
				                      width: part.width / area.width, height: part.height / area.height)))
			}
		}
	}
}

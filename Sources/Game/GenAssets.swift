//Gera, com o proprio Core Graphics, o tileset de predio e o carro usados pela
//demo top-down (a demo do jogo nao tinha arte de cidade). Rodado uma vez por
//`--gen-assets <dir>`; os PNGs resultantes ficam versionados no repo.
//
//Indices do tileset (grade 4x4 de 32px), na ordem que a cena usa:
//  0 rua   2 parede (janelas)   3 telhado verde-azulado   4 telhado laranja
//  5 telhado ardosia

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum GenAssets
{
	static func run(into dir: URL)
	{
		try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
		generateTiles(to: dir.appendingPathComponent("bld_tiles.png"))
		generateCar(to: dir.appendingPathComponent("car.png"))
		FileHandle.standardError.write(Data("assets gerados em \(dir.path)\n".utf8))
	}

	//Contexto de bitmap em y-para-baixo (origem no topo), como o resto do motor
	private static func makeContext(_ width: Int, _ height: Int) -> CGContext
	{
		let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
		                    bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
		                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
		ctx.translateBy(x: 0, y: CGFloat(height))
		ctx.scaleBy(x: 1, y: -1)
		return ctx
	}

	private static func save(_ ctx: CGContext, to url: URL)
	{
		guard let image = ctx.makeImage(),
		      let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
		else { return }
		CGImageDestinationAddImage(dest, image, nil)
		CGImageDestinationFinalize(dest)
	}

	private static func rgb(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) -> CGColor
	{
		return CGColor(red: r, green: g, blue: b, alpha: a)
	}

	// ---- tileset ------------------------------------------------------------

	private static func generateTiles(to url: URL)
	{
		let tile = 32
		let ctx = makeContext(tile * 4, tile * 4)

		//(coluna, linha) da grade a partir do indice
		func origin(_ index: Int) -> (Int, Int) { return ((index % 4) * tile, (index / 4) * tile) }

		//RUA (indice 0): asfalto escuro com faixa central tracejada
		drawStreet(ctx, origin(0), tile)

		//PAREDE (indice 2): base com uma grade de janelas acesas
		drawWall(ctx, origin(2), tile, base: rgb(0.42, 0.45, 0.52))

		//TELHADOS (indices 3, 4, 5): retangulo com borda mais escura
		drawRoof(ctx, origin(3), tile, fill: rgb(0.20, 0.55, 0.55))
		drawRoof(ctx, origin(4), tile, fill: rgb(0.80, 0.45, 0.20))
		drawRoof(ctx, origin(5), tile, fill: rgb(0.45, 0.48, 0.55))

		save(ctx, to: url)
	}

	private static func drawStreet(_ ctx: CGContext, _ o: (Int, Int), _ tile: Int)
	{
		let (ox, oy) = (CGFloat(o.0), CGFloat(o.1))
		ctx.setFillColor(rgb(0.15, 0.15, 0.17))
		ctx.fill(CGRect(x: ox, y: oy, width: CGFloat(tile), height: CGFloat(tile)))
		ctx.setFillColor(rgb(0.55, 0.55, 0.35))
		var y = oy + 3
		while y < oy + CGFloat(tile) - 2
		{
			ctx.fill(CGRect(x: ox + CGFloat(tile) / 2 - 1, y: y, width: 2, height: 6))
			y += 11
		}
	}

	private static func drawWall(_ ctx: CGContext, _ o: (Int, Int), _ tile: Int, base: CGColor)
	{
		let (ox, oy) = (CGFloat(o.0), CGFloat(o.1))
		ctx.setFillColor(base)
		ctx.fill(CGRect(x: ox, y: oy, width: CGFloat(tile), height: CGFloat(tile)))

		//Grade de janelas 3x3
		ctx.setFillColor(rgb(0.85, 0.85, 0.45))
		let pad: CGFloat = 5
		let gap: CGFloat = 3
		let win = (CGFloat(tile) - pad * 2 - gap * 2) / 3
		for r in 0 ..< 3
		{
			for c in 0 ..< 3
			{
				let x = ox + pad + CGFloat(c) * (win + gap)
				let y = oy + pad + CGFloat(r) * (win + gap)
				ctx.fill(CGRect(x: x, y: y, width: win, height: win))
			}
		}
	}

	private static func drawRoof(_ ctx: CGContext, _ o: (Int, Int), _ tile: Int, fill: CGColor)
	{
		let (ox, oy) = (CGFloat(o.0), CGFloat(o.1))
		ctx.setFillColor(rgb(0.10, 0.10, 0.12))
		ctx.fill(CGRect(x: ox, y: oy, width: CGFloat(tile), height: CGFloat(tile)))
		ctx.setFillColor(fill)
		ctx.fill(CGRect(x: ox + 2, y: oy + 2, width: CGFloat(tile) - 4, height: CGFloat(tile) - 4))
	}

	// ---- carro (aponta para cima) -------------------------------------------

	private static func generateCar(to url: URL)
	{
		let w = 24, h = 40
		let ctx = makeContext(w, h)

		//Corpo vermelho
		ctx.setFillColor(rgb(0.85, 0.15, 0.15))
		ctx.fill(CGRect(x: 3, y: 2, width: CGFloat(w) - 6, height: CGFloat(h) - 4))

		//Para-brisas (frente, no topo) e vidro traseiro
		ctx.setFillColor(rgb(0.20, 0.35, 0.45))
		ctx.fill(CGRect(x: 5, y: 5, width: CGFloat(w) - 10, height: 8))
		ctx.fill(CGRect(x: 5, y: CGFloat(h) - 14, width: CGFloat(w) - 10, height: 8))

		//Rodas escuras
		ctx.setFillColor(rgb(0.08, 0.08, 0.08))
		ctx.fill(CGRect(x: 1, y: 8, width: 3, height: 8))
		ctx.fill(CGRect(x: CGFloat(w) - 4, y: 8, width: 3, height: 8))
		ctx.fill(CGRect(x: 1, y: CGFloat(h) - 16, width: 3, height: 8))
		ctx.fill(CGRect(x: CGFloat(w) - 4, y: CGFloat(h) - 16, width: 3, height: 8))

		save(ctx, to: url)
	}
}

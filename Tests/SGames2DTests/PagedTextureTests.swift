//Uma imagem maior que o limite da GPU: o renderer Metal a divide em paginas, e
//o desenho sai igual ao da imagem inteira, em qualquer dos tres jeitos de
//desenhar, girado, espelhado e atravessando um corte.

import CoreGraphics
import Metal
import XCTest
@testable import SGames2D
@testable import SGames2DHost

final class PagedTextureTests: XCTestCase
{
	private func renderer() throws -> SGMetalRenderer
	{
		guard let device = MTLCreateSystemDefaultDevice(), let r = SGMetalRenderer(device: device) else
		{
			throw XCTSkip("sem GPU Metal nesta maquina")
		}
		r.useOffscreenTarget(width: 300, height: 300)
		return r
	}

	//Cada pixel diz a linha e a coluna de onde veio
	private func chart(width: Int, height: Int) throws -> SGImage
	{
		var bytes = [UInt8](repeating: 255, count: width * height * 4)
		for y in 0 ..< height
		{
			for x in 0 ..< width
			{
				let i = (y * width + x) * 4
				bytes[i] = UInt8(x % 256)
				bytes[i + 1] = UInt8(y % 256)
				bytes[i + 2] = UInt8(y / 256)
			}
		}
		let g = try XCTUnwrap(CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
		                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
		return SGImage(cgImage: try XCTUnwrap(g.makeImage()), id: "carta")
	}

	private func draw(_ r: SGMetalRenderer, scale: Double, _ image: SGImage) throws -> [UInt8]
	{
		let size = CGSize(width: 300 / scale, height: 300 / scale)
		r.begin(viewport: SGViewport(designSize: size, screenSize: CGSize(width: 300, height: 300)), clearColor: .black)
		r.drawImage(image, source: CGRect(x: 10, y: 20, width: 70, height: 90), position: SGVector2D(60, 60), rotation: 0.5, flipX: true)
		r.drawImageRect(image, source: CGRect(x: 0, y: 0, width: 100, height: 150), destination: CGRect(x: 120, y: 5, width: 100, height: 150))
		r.drawImageParallelogram(image, source: CGRect(x: 40, y: 50, width: 50, height: 60), origin: SGVector2D(20, 160),
		                         edge: SGVector2D(90, 20), rise: SGVector2D(-10, 80), opacity: 1)
		r.end()
		return try XCTUnwrap(r.readOffscreenPixels()).pixels
	}

	func testDivididaDesenhaIgualAInteira() throws
	{
		let r = try renderer()
		let image = try chart(width: 100, height: 150)
		//Ampliando (nearest) e reduzindo (linear): no segundo a conta da GPU
		//arredonda diferente em cada textura
		for (scale, tolerance) in [(1.0, 1), (0.8, 3)]
		{
			r.setTextureLimit(16384)
			let whole = try draw(r, scale: scale, image)
			r.setTextureLimit(64)
			let paged = try draw(r, scale: scale, image)
			let different = zip(whole, paged).filter { abs(Int($0) - Int($1)) > tolerance }.count
			//Na escala 1 um ponto girado pode cair em cima da divisa entre dois texels
			XCTAssertLessThan(different, whole.count / 2000, "escala \(scale)")
			XCTAssertGreaterThan(whole.filter { $0 > 0 }.count, whole.count / 3, "algo foi desenhado")
		}
	}

	func testFolhaAlemDoLimiteDaPlaca() throws
	{
		let r = try renderer()
		//A folha da MakeMeDev: 255 linhas de 8 quadros de 96
		let image = try chart(width: 768, height: 24480)
		r.begin(viewport: SGViewport(designSize: CGSize(width: 300, height: 300), screenSize: CGSize(width: 300, height: 300)),
		        clearColor: .black)
		//O quadro que o corte em 16382 atravessa, e um do fim da folha
		r.drawImageRect(image, source: CGRect(x: 96, y: 170 * 96, width: 96, height: 96), destination: CGRect(x: 0, y: 0, width: 96, height: 96))
		r.drawImageRect(image, source: CGRect(x: 0, y: 254 * 96, width: 96, height: 96), destination: CGRect(x: 100, y: 0, width: 96, height: 96))
		r.end()
		let pixels = try XCTUnwrap(r.readOffscreenPixels())
		for y in [0, 40, 61, 62, 63, 64, 95]
		{
			for (x, firstRow, firstColumn) in [(30, 170 * 96, 96), (130, 254 * 96, 0)]
			{
				let row = firstRow + y
				let p = try XCTUnwrap(pixels.pixel(x: x, y: y))
				XCTAssertEqual([p.r, p.g, p.b], [firstColumn + 30, row % 256, row / 256], "linha \(row)")
			}
		}
	}

	func testSoAsPaginasUsadasVaoParaAPlaca() throws
	{
		var uploads: [CGRect] = []
		let device = try XCTUnwrap(MTLCreateSystemDefaultDevice() ?? { throw XCTSkip("sem GPU") }())
		let paged = SGPagedTexture(try chart(width: 30, height: 300).cgImage, limit: 100)
		{
			uploads.append(CGRect(x: 0, y: 0, width: $0.width, height: $0.height))
			let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: $0.width, height: $0.height, mipmapped: false)
			return device.makeTexture(descriptor: d)
		}
		var parts: [CGRect] = []
		paged.forEachPiece(CGRect(x: 0, y: 0, width: 30, height: 50)) { parts.append($0.part) }
		XCTAssertEqual(paged.loadedPages, 1)
		paged.forEachPiece(CGRect(x: 0, y: 90, width: 30, height: 20)) { parts.append($0.part) }
		XCTAssertEqual(parts.map { $0.height }, [50, 8, 12], "o corte fica em 98")
		XCTAssertTrue(uploads.allSatisfy { $0.height <= 100 })
		paged.forEachPiece(CGRect(x: 0, y: 400, width: 30, height: 20)) { _ in XCTFail("fora da imagem") }
	}
}

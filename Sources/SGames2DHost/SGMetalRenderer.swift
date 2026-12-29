/***********************************************************************
*Name: SGMetalRenderer
*Description: the SGRenderer on the GPU. Every draw becomes textured
*             triangles in DESIGN space (the transform stack is applied on
*             the CPU, the same SGRenderStack the other renderers use, so
*             cullRect and the draw lists stay identical); consecutive draws
*             with the same texture, scissor and clip depth merge into one
*             draw call; end() encodes the whole frame in a single render
*             pass and presents the CAMetalLayer drawable. Clips: an
*             axis-aligned rectangle becomes a scissor, anything else goes
*             through the stencil buffer (nested by depth). Text is
*             rasterised by CoreText into a cached texture at device
*             resolution. Shapes use a 1x1 white texture. Pixel art keeps
*             nearest sampling. An offscreen mode renders into a readable
*             texture for the tests. The CoreGraphics renderer remains for
*             headless work and as a fallback.
*Author: Silvano Malfatti
************************************************************************/

import CoreGraphics
import CoreText
import Foundation
import Metal
import QuartzCore
import SGames2D
import simd

//Um pixel lido do alvo offscreen (0...255)
public struct SGPixel: Equatable
{
	public let r: Int, g: Int, b: Int, a: Int

	public init(r: Int, g: Int, b: Int, a: Int)
	{
		self.r = r; self.g = g; self.b = b; self.a = a
	}
}

//O alvo offscreen inteiro: BGRA por pixel, linhas de cima para baixo
public struct SGPixelBuffer
{
	public let pixels: [UInt8]
	public let width: Int
	public let height: Int

	public func pixel(x: Int, y: Int) -> SGPixel?
	{
		guard x >= 0, y >= 0, x < width, y < height else { return nil }
		let i = (y * width + x) * 4
		return SGPixel(r: Int(pixels[i + 2]), g: Int(pixels[i + 1]), b: Int(pixels[i]), a: Int(pixels[i + 3]))
	}
}

public final class SGMetalRenderer: SGRenderer
{
	// ---- GPU ------------------------------------------------------------------

	private let device: MTLDevice
	private let queue: MTLCommandQueue
	private let colorPipeline: MTLRenderPipelineState
	private let stencilPipeline: MTLRenderPipelineState
	private let stencilIncrement: MTLDepthStencilState
	private let stencilDecrement: MTLDepthStencilState
	private let stencilTest: MTLDepthStencilState
	private let stencilNone: MTLDepthStencilState
	private let nearestSampler: MTLSamplerState
	private let linearSampler: MTLSamplerState
	private let whiteTexture: MTLTexture

	//A camada da tela (host) ou o alvo offscreen (testes)
	public weak var layer: CAMetalLayer?
	private var offscreenTarget: MTLTexture?
	private var stencilTexture: MTLTexture?

	public var pixelArt = true
	public var letterboxColor = SGColor.black

	// ---- estado do quadro --------------------------------------------------------

	private struct Vertex
	{
		var x: Float, y: Float
		var u: Float, v: Float
		var r: Float, g: Float, b: Float, a: Float
	}

	private enum DrawKind
	{
		case color, stencilIn, stencilOut
	}

	private struct Draw
	{
		var kind: DrawKind
		var texture: MTLTexture?
		var start: Int
		var count: Int
		var scissor: CGRect?      //em pixels do alvo
		var stencilDepth: Int     //clips por stencil ativos
		var linear: Bool
	}

	private enum FrameKind
	{
		case transform
		case scissor(previous: CGRect?)
		case stencil(vertices: [Vertex])
	}

	private let stack = SGRenderStack()
	private var frames: [FrameKind] = []
	private var vertices: [Vertex] = []
	private var draws: [Draw] = []
	private var scissor: CGRect?
	private var stencilDepth = 0
	private var clearColor = SGColor.black
	private var viewport: SGViewport?
	private var targetSize = CGSize.zero
	private var contentsScale = 1.0
	private var began = false

	public var interpolation = 1.0
	public var cullRect: CGRect { return stack.cull }

	//Contadores do ultimo quadro
	public private(set) var drawCalls = 0
	public private(set) var vertexCount = 0
	public private(set) var culledCalls = 0

	// ---- texturas ---------------------------------------------------------------

	private struct TextEntry
	{
		let texture: MTLTexture
		let ascent: Double
		let descent: Double
	}

	private var textures: [ObjectIdentifier: SGPagedTexture] = [:]
	//Maior lado de uma textura; uma imagem alem disso e dividida em paginas
	private var textureLimit = 16384
	private var textTextures: [TextKey: TextEntry] = [:]
	private var textOrder: [TextKey] = []
	private let maxTextTextures = 256

	private struct TextKey: Hashable
	{
		let text: String
		let style: SGTextStyle
		let scale: Int   //escala de rasterizacao em centesimos
	}

	// ---- inicializacao -----------------------------------------------------------

	private static let shaderSource = """
	#include <metal_stdlib>
	using namespace metal;
	struct VertexIn { float2 position [[attribute(0)]]; float2 uv [[attribute(1)]]; float4 color [[attribute(2)]]; };
	struct VertexOut { float4 position [[position]]; float2 uv; float4 color; };
	struct Uniforms { float4x4 matrix; };
	vertex VertexOut sg_vertex(VertexIn in [[stage_in]], constant Uniforms& u [[buffer(1)]])
	{
		VertexOut out;
		out.position = u.matrix * float4(in.position, 0.0, 1.0);
		out.uv = in.uv;
		out.color = in.color;
		return out;
	}
	fragment float4 sg_fragment(VertexOut in [[stage_in]], texture2d<float> tex [[texture(0)]], sampler smp [[sampler(0)]])
	{
		float4 c = tex.sample(smp, in.uv);
		return c * in.color;
	}
	"""

	public init?(device: MTLDevice? = MTLCreateSystemDefaultDevice())
	{
		guard let device = device, let queue = device.makeCommandQueue() else { return nil }
		self.device = device
		self.queue = queue

		do
		{
			let library = try device.makeLibrary(source: SGMetalRenderer.shaderSource, options: nil)
			guard let vertexFunction = library.makeFunction(name: "sg_vertex"),
			      let fragmentFunction = library.makeFunction(name: "sg_fragment")
			else
			{
				return nil
			}

			let vertexDescriptor = MTLVertexDescriptor()
			vertexDescriptor.attributes[0].format = .float2
			vertexDescriptor.attributes[0].offset = 0
			vertexDescriptor.attributes[0].bufferIndex = 0
			vertexDescriptor.attributes[1].format = .float2
			vertexDescriptor.attributes[1].offset = 8
			vertexDescriptor.attributes[1].bufferIndex = 0
			vertexDescriptor.attributes[2].format = .float4
			vertexDescriptor.attributes[2].offset = 16
			vertexDescriptor.attributes[2].bufferIndex = 0
			vertexDescriptor.layouts[0].stride = MemoryLayout<Vertex>.stride

			let color = MTLRenderPipelineDescriptor()
			color.vertexFunction = vertexFunction
			color.fragmentFunction = fragmentFunction
			color.vertexDescriptor = vertexDescriptor
			color.colorAttachments[0].pixelFormat = .bgra8Unorm
			color.colorAttachments[0].isBlendingEnabled = true
			color.colorAttachments[0].rgbBlendOperation = .add
			color.colorAttachments[0].alphaBlendOperation = .add
			color.colorAttachments[0].sourceRGBBlendFactor = .one            //texturas premultiplicadas
			color.colorAttachments[0].sourceAlphaBlendFactor = .one
			color.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
			color.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha
			color.stencilAttachmentPixelFormat = .stencil8
			colorPipeline = try device.makeRenderPipelineState(descriptor: color)

			//Pipeline que so escreve no stencil
			let stencil = MTLRenderPipelineDescriptor()
			stencil.vertexFunction = vertexFunction
			stencil.fragmentFunction = fragmentFunction
			stencil.vertexDescriptor = vertexDescriptor
			stencil.colorAttachments[0].pixelFormat = .bgra8Unorm
			stencil.colorAttachments[0].writeMask = []
			stencil.stencilAttachmentPixelFormat = .stencil8
			stencilPipeline = try device.makeRenderPipelineState(descriptor: stencil)
		}
		catch
		{
			SGLog.error("SGMetalRenderer: falha ao compilar os shaders: \(error)")
			return nil
		}

		func stencilState(_ op: MTLStencilOperation, compare: MTLCompareFunction, write: Bool) -> MTLDepthStencilState?
		{
			let s = MTLStencilDescriptor()
			s.stencilCompareFunction = compare
			s.depthStencilPassOperation = op
			s.stencilFailureOperation = .keep
			s.depthFailureOperation = .keep
			s.readMask = 0xFF
			s.writeMask = write ? 0xFF : 0
			let d = MTLDepthStencilDescriptor()
			d.frontFaceStencil = s
			d.backFaceStencil = s
			return device.makeDepthStencilState(descriptor: d)
		}

		guard let inc = stencilState(.incrementClamp, compare: .always, write: true),
		      let dec = stencilState(.decrementClamp, compare: .always, write: true),
		      let test = stencilState(.keep, compare: .equal, write: false),
		      let none = stencilState(.keep, compare: .always, write: false)
		else
		{
			return nil
		}
		stencilIncrement = inc
		stencilDecrement = dec
		stencilTest = test
		stencilNone = none

		let nearest = MTLSamplerDescriptor()
		nearest.minFilter = .nearest
		nearest.magFilter = .nearest
		let linear = MTLSamplerDescriptor()
		linear.minFilter = .linear
		linear.magFilter = .linear
		guard let ns = device.makeSamplerState(descriptor: nearest),
		      let ls = device.makeSamplerState(descriptor: linear)
		else
		{
			return nil
		}
		nearestSampler = ns
		linearSampler = ls

		//1x1 branco para as formas
		let whiteDescriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: 1, height: 1, mipmapped: false)
		guard let white = device.makeTexture(descriptor: whiteDescriptor) else { return nil }
		var pixel: [UInt8] = [255, 255, 255, 255]
		white.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: &pixel, bytesPerRow: 4)
		whiteTexture = white
		textureLimit = SGPagedTexture.limit(of: device)
	}

	// ---- alvos --------------------------------------------------------------------

	//Renderiza para uma textura legivel (testes); tamanho em pixels
	public func useOffscreenTarget(width: Int, height: Int)
	{
		let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: max(1, width), height: max(1, height), mipmapped: false)
		d.usage = [.renderTarget, .shaderRead]
		//No macOS Intel uma textura legivel pela CPU e "managed" e precisa de um
		//blit de sincronizacao antes da leitura; no iOS e "shared"
		#if os(macOS)
		d.storageMode = .managed
		#else
		d.storageMode = .shared
		#endif
		offscreenTarget = device.makeTexture(descriptor: d)
		layer = nil
	}

	//Le o alvo offscreen depois de end()
	public func readOffscreenPixels() -> SGPixelBuffer?
	{
		guard let target = offscreenTarget else { return nil }
		let w = target.width
		let h = target.height
		var bytes = [UInt8](repeating: 0, count: w * h * 4)
		bytes.withUnsafeMutableBytes
		{
			target.getBytes($0.baseAddress!, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
		}
		return SGPixelBuffer(pixels: bytes, width: w, height: h)
	}

	public func offscreenPixel(x: Int, y: Int) -> SGPixel?
	{
		return readOffscreenPixels()?.pixel(x: x, y: y)
	}

	private func ensureStencil(width: Int, height: Int)
	{
		if let s = stencilTexture, s.width == width, s.height == height { return }
		let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .stencil8, width: max(1, width), height: max(1, height), mipmapped: false)
		d.usage = .renderTarget
		d.storageMode = .private
		stencilTexture = device.makeTexture(descriptor: d)
	}

	// ---- quadro --------------------------------------------------------------------

	public func begin(viewport: SGViewport, clearColor: SGColor)
	{
		self.viewport = viewport
		self.clearColor = clearColor
		stack.reset(cull: viewport.visibleRect)
		frames.removeAll(keepingCapacity: true)
		vertices.removeAll(keepingCapacity: true)
		draws.removeAll(keepingCapacity: true)
		drawCalls = 0
		vertexCount = 0
		culledCalls = 0
		stencilDepth = 0

		if let layer = layer
		{
			targetSize = layer.drawableSize
			contentsScale = Double(layer.contentsScale)
		}
		else if let target = offscreenTarget
		{
			targetSize = CGSize(width: target.width, height: target.height)
			contentsScale = Double(target.width) / max(1, Double(viewport.screenSize.width))
		}

		//O design visivel: fora dele ficam as tarjas (o clear do passe)
		scissor = pixelRect(viewport.screenVisibleRect)
		began = true

		//Limpa a area do design com a cor da cena
		let v = viewport.visibleRect
		appendQuad(texture: nil, CGRect(x: v.minX, y: v.minY, width: v.width, height: v.height), color: clearColor, opacity: 1)
	}

	public func end()
	{
		guard began else { return }
		began = false
		while stack.depth > 0 { pop() }

		guard let commandBuffer = queue.makeCommandBuffer() else { return }
		let drawable = layer?.nextDrawable()
		guard let target = drawable?.texture ?? offscreenTarget else { return }
		ensureStencil(width: target.width, height: target.height)

		let pass = MTLRenderPassDescriptor()
		pass.colorAttachments[0].texture = target
		pass.colorAttachments[0].loadAction = .clear
		pass.colorAttachments[0].storeAction = .store
		pass.colorAttachments[0].clearColor = MTLClearColor(red: letterboxColor.red, green: letterboxColor.green,
		                                                    blue: letterboxColor.blue, alpha: 1)
		pass.stencilAttachment.texture = stencilTexture
		pass.stencilAttachment.loadAction = .clear
		pass.stencilAttachment.storeAction = .dontCare
		pass.stencilAttachment.clearStencil = 0

		guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else { return }
		encode(encoder, target: target)
		encoder.endEncoding()

		if let drawable = drawable { commandBuffer.present(drawable) }

		#if os(macOS)
		if let target = offscreenTarget, target.storageMode == .managed, let blit = commandBuffer.makeBlitCommandEncoder()
		{
			blit.synchronize(resource: target)
			blit.endEncoding()
		}
		#endif

		commandBuffer.commit()
		if offscreenTarget != nil { commandBuffer.waitUntilCompleted() }
	}

	private func encode(_ encoder: MTLRenderCommandEncoder, target: MTLTexture)
	{
		guard let viewport = viewport, !vertices.isEmpty,
		      let buffer = device.makeBuffer(bytes: vertices, length: vertices.count * MemoryLayout<Vertex>.stride, options: [])
		else
		{
			return
		}

		//design -> tela (pontos) -> pixels -> NDC (y para cima)
		let s = viewport.screenTransform
		let px = contentsScale
		let w = Double(target.width)
		let h = Double(target.height)
		var matrix = matrix_float4x4(columns: (
			SIMD4<Float>(Float(Double(s.a) * px * 2 / w), 0, 0, 0),
			SIMD4<Float>(0, Float(-Double(s.d) * px * 2 / h), 0, 0),
			SIMD4<Float>(0, 0, 1, 0),
			SIMD4<Float>(Float(Double(s.tx) * px * 2 / w - 1), Float(1 - Double(s.ty) * px * 2 / h), 0, 1)))

		encoder.setVertexBuffer(buffer, offset: 0, index: 0)
		encoder.setVertexBytes(&matrix, length: MemoryLayout<matrix_float4x4>.stride, index: 1)
		vertexCount = vertices.count

		for draw in draws where draw.count > 0
		{
			let rect = draw.scissor.map { clampScissor($0, target) } ?? MTLScissorRect(x: 0, y: 0, width: target.width, height: target.height)
			if rect.width == 0 || rect.height == 0 { continue }
			encoder.setScissorRect(rect)

			switch draw.kind
			{
			case .color:
				encoder.setRenderPipelineState(colorPipeline)
				encoder.setDepthStencilState(draw.stencilDepth > 0 ? stencilTest : stencilNone)
				encoder.setStencilReferenceValue(UInt32(draw.stencilDepth))
				encoder.setFragmentTexture(draw.texture ?? whiteTexture, index: 0)
				encoder.setFragmentSamplerState(draw.linear ? linearSampler : nearestSampler, index: 0)
			case .stencilIn:
				encoder.setRenderPipelineState(stencilPipeline)
				encoder.setDepthStencilState(stencilIncrement)
				encoder.setFragmentTexture(whiteTexture, index: 0)
				encoder.setFragmentSamplerState(nearestSampler, index: 0)
			case .stencilOut:
				encoder.setRenderPipelineState(stencilPipeline)
				encoder.setDepthStencilState(stencilDecrement)
				encoder.setFragmentTexture(whiteTexture, index: 0)
				encoder.setFragmentSamplerState(nearestSampler, index: 0)
			}

			encoder.drawPrimitives(type: .triangle, vertexStart: draw.start, vertexCount: draw.count)
			drawCalls += 1
		}
	}

	private func clampScissor(_ r: CGRect, _ target: MTLTexture) -> MTLScissorRect
	{
		let x0 = max(0, min(target.width, Int(r.minX.rounded(.down))))
		let y0 = max(0, min(target.height, Int(r.minY.rounded(.down))))
		let x1 = max(0, min(target.width, Int(r.maxX.rounded(.up))))
		let y1 = max(0, min(target.height, Int(r.maxY.rounded(.up))))
		return MTLScissorRect(x: x0, y: y0, width: max(0, x1 - x0), height: max(0, y1 - y0))
	}

	//Retangulo em pontos de tela -> pixels do alvo
	private func pixelRect(_ screen: CGRect) -> CGRect
	{
		return CGRect(x: screen.minX * contentsScale, y: screen.minY * contentsScale,
		              width: screen.width * contentsScale, height: screen.height * contentsScale)
	}

	// ---- pilha -------------------------------------------------------------------------

	public func pushCamera(_ camera: SGCamera)
	{
		stack.pushLocal(camera.transform(alpha: interpolation))
		frames.append(.transform)
	}

	public func pushTransform(translation: SGVector2D, rotation: Double, scale: SGVector2D)
	{
		stack.pushLocal(CGAffineTransform.compose(x: translation.x, y: translation.y, rotation: rotation,
		                                          scaleX: scale.x, scaleY: scale.y))
		frames.append(.transform)
	}

	public func pushAffine(_ transform: CGAffineTransform)
	{
		stack.pushLocal(transform)
		frames.append(.transform)
	}

	public func pushClipRect(_ rect: CGRect)
	{
		let current = stack.current
		stack.pushClip(rect)

		//Alinhado aos eixos no design: um scissor; girado: stencil
		if current.b == 0 && current.c == 0, let viewport = viewport
		{
			let design = rect.applying(current)
			let pixels = pixelRect(design.applying(viewport.screenTransform))
			frames.append(.scissor(previous: scissor))
			scissor = scissor.map { $0.intersection(pixels) } ?? pixels
			if scissor?.isNull == true { scissor = .zero }
		}
		else
		{
			let corners = [SGVector2D(Double(rect.minX), Double(rect.minY)), SGVector2D(Double(rect.maxX), Double(rect.minY)),
			               SGVector2D(Double(rect.maxX), Double(rect.maxY)), SGVector2D(Double(rect.minX), Double(rect.maxY))]
			pushStencil(corners.map { current.apply($0) })
		}
	}

	public func pushClipPolygon(_ points: [SGVector2D])
	{
		let current = stack.current
		stack.pushClip(CGRect.boundsOf(points))
		pushStencil(points.map { current.apply($0) })
	}

	//Marca o poligono (ja em design) no stencil; o desenho seguinte so passa
	//onde o valor do stencil e igual a profundidade
	private func pushStencil(_ design: [SGVector2D])
	{
		let shape = triangulate(design, color: .white, opacity: 1)
		frames.append(.stencil(vertices: shape))
		appendDraw(kind: .stencilIn, texture: nil, shape, linear: false)
		stencilDepth += 1
	}

	public func pop()
	{
		guard stack.pop() != nil, let frame = frames.popLast() else { return }
		switch frame
		{
		case .transform:
			break
		case .scissor(let previous):
			scissor = previous
		case .stencil(let shape):
			stencilDepth -= 1
			appendDraw(kind: .stencilOut, texture: nil, shape, linear: false)
		}
	}

	// ---- geracao de vertices --------------------------------------------------------

	private func isVisible(_ bounds: CGRect) -> Bool
	{
		let cull = stack.cull
		if cull.isUnbounded || bounds.intersects(cull) { return true }
		culledCalls += 1
		return false
	}

	private func vertex(_ p: SGVector2D, _ u: Double, _ v: Double, _ color: SGColor, _ opacity: Double) -> Vertex
	{
		//Cor premultiplicada, como as texturas
		let a = Float(color.alpha * opacity)
		return Vertex(x: Float(p.x), y: Float(p.y), u: Float(u), v: Float(v),
		              r: Float(color.red) * a, g: Float(color.green) * a, b: Float(color.blue) * a, a: a)
	}

	//Dois triangulos de um quadrilatero (p0 p1 p2 p3 em ordem)
	private func quad(_ p: [SGVector2D], _ uv: [(Double, Double)], color: SGColor, opacity: Double) -> [Vertex]
	{
		return [vertex(p[0], uv[0].0, uv[0].1, color, opacity), vertex(p[1], uv[1].0, uv[1].1, color, opacity),
		        vertex(p[2], uv[2].0, uv[2].1, color, opacity),
		        vertex(p[0], uv[0].0, uv[0].1, color, opacity), vertex(p[2], uv[2].0, uv[2].1, color, opacity),
		        vertex(p[3], uv[3].0, uv[3].1, color, opacity)]
	}

	//Leque a partir do primeiro ponto: so para poligonos convexos (circulos)
	private func fan(_ points: [SGVector2D], color: SGColor, opacity: Double, u: Double, v: Double) -> [Vertex]
	{
		guard points.count >= 3 else { return [] }
		var out: [Vertex] = []
		out.reserveCapacity((points.count - 2) * 3)
		for i in 1 ..< points.count - 1
		{
			out.append(vertex(points[0], u, v, color, opacity))
			out.append(vertex(points[i], u, v, color, opacity))
			out.append(vertex(points[i + 1], u, v, color, opacity))
		}
		return out
	}

	//Um poligono simples qualquer (concavo inclusive) por corte de orelhas,
	//como o CoreGraphics preenche um path. Um leque cobriria area fora do
	//poligono e, no stencil, contaria duas vezes onde os triangulos se
	//sobrepoem (buraco no clip). Poligonos degenerados caem no leque.
	private func triangulate(_ points: [SGVector2D], color: SGColor, opacity: Double) -> [Vertex]
	{
		guard points.count > 3 else { return fan(points, color: color, opacity: opacity, u: 0, v: 0) }

		var indices = Array(points.indices)
		if SGMetalRenderer.signedArea(points) < 0 { indices.reverse() }

		var out: [Vertex] = []
		out.reserveCapacity((points.count - 2) * 3)
		var attempts = 0
		while indices.count > 3 && attempts <= points.count * points.count, let ear = SGMetalRenderer.ear(points, indices)
		{
			attempts += 1
			out.append(vertex(points[ear.a], 0, 0, color, opacity))
			out.append(vertex(points[ear.b], 0, 0, color, opacity))
			out.append(vertex(points[ear.c], 0, 0, color, opacity))
			indices.remove(at: ear.position)
		}
		out.append(contentsOf: fan(indices.map { points[$0] }, color: color, opacity: opacity, u: 0, v: 0))
		return out
	}

	private static func signedArea(_ points: [SGVector2D]) -> Double
	{
		var area = 0.0
		for i in points.indices
		{
			let a = points[i]
			let b = points[(i + 1) % points.count]
			area += a.x * b.y - b.x * a.y
		}
		return area
	}

	private static func cross(_ a: SGVector2D, _ b: SGVector2D, _ c: SGVector2D) -> Double
	{
		return (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
	}

	private struct Ear
	{
		let position: Int
		let a: Int
		let b: Int
		let c: Int
	}

	//Uma orelha: vertice convexo cujo triangulo com os vizinhos nao contem
	//outro vertice do poligono (o que sobra dele)
	private static func ear(_ points: [SGVector2D], _ indices: [Int]) -> Ear?
	{
		for i in 0 ..< indices.count
		{
			let ia = indices[(i + indices.count - 1) % indices.count]
			let ib = indices[i]
			let ic = indices[(i + 1) % indices.count]
			let a = points[ia], b = points[ib], c = points[ic]
			if cross(a, b, c) <= 1e-9 { continue }   //vertice reflexo ou colinear

			let blocked = indices.contains
			{
				j in
				j != ia && j != ib && j != ic
					&& cross(a, b, points[j]) > 1e-9 && cross(b, c, points[j]) > 1e-9 && cross(c, a, points[j]) > 1e-9
			}
			if !blocked { return Ear(position: i, a: ia, b: ib, c: ic) }
		}
		return nil
	}

	//Nearest ao ampliar pixel art; linear ao REDUZIR, porque nearest descarta
	//colunas de texel de forma irregular (moire nos tiles quando a escala
	//design -> tela e fracionaria, como em todo iPhone)
	private func samplesLinear(sourceSize: CGSize, designSize: CGSize, _ transform: CGAffineTransform) -> Bool
	{
		if !pixelArt { return true }
		guard let viewport = viewport else { return false }
		let px = viewport.scale * contentsScale
		let sx = Double(hypot(transform.a, transform.b)) * px
		let sy = Double(hypot(transform.c, transform.d)) * px
		return Double(designSize.width) * sx < Double(sourceSize.width) - 0.5
			|| Double(designSize.height) * sy < Double(sourceSize.height) - 0.5
	}

	/***********************************************************
	*Name: appendImage
	*Description: a source rectangle onto the parallelogram origin, edge,
	*             rise, already in design space. With linear sampling the
	*             source shrinks half a texel so as not to bleed the
	*             neighbour on the sheet (the Dart engine's inset rule, here
	*             inside the renderer). A source that crosses a cut of a
	*             paged texture becomes one quad a page.
	*Parameters: SGImage, CGRect, SGVector2D, SGVector2D, SGVector2D, SGColor,
	*            Double, Bool
	*Return: none
	************************************************************/
	private func appendImage(_ image: SGImage, _ source: CGRect, origin: SGVector2D, edge: SGVector2D, rise: SGVector2D,
	                         color: SGColor, opacity: Double, linear: Bool)
	{
		guard source.width > 0, source.height > 0 else { return }
		var s = source
		if linear && s.width > 1 && s.height > 1 { s = s.insetBy(dx: 0.5, dy: 0.5) }

		texture(for: image).forEachPiece(s)
		{
			piece in
			let a = Double((piece.part.minX - s.minX) / s.width), b = Double((piece.part.maxX - s.minX) / s.width)
			let c = Double((piece.part.minY - s.minY) / s.height), d = Double((piece.part.maxY - s.minY) / s.height)
			let p = [origin + edge * a + rise * c, origin + edge * b + rise * c,
			         origin + edge * b + rise * d, origin + edge * a + rise * d]
			let u0 = Double(piece.uv.minX), u1 = Double(piece.uv.maxX)
			let v0 = Double(piece.uv.minY), v1 = Double(piece.uv.maxY)
			appendDraw(kind: .color, texture: piece.texture,
			           quad(p, [(u0, v0), (u1, v0), (u1, v1), (u0, v1)], color: color, opacity: opacity), linear: linear)
		}
	}

	//O mesmo, para um retangulo em espaco local levado pela transformacao
	private func appendImage(_ image: SGImage, _ source: CGRect, _ rect: CGRect, _ t: CGAffineTransform,
	                         color: SGColor, opacity: Double, linear: Bool)
	{
		let origin = t.apply(SGVector2D(Double(rect.minX), Double(rect.minY)))
		appendImage(image, source, origin: origin,
		            edge: t.apply(SGVector2D(Double(rect.maxX), Double(rect.minY))) - origin,
		            rise: t.apply(SGVector2D(Double(rect.minX), Double(rect.maxY))) - origin,
		            color: color, opacity: opacity, linear: linear)
	}

	private func appendDraw(kind: DrawKind, texture: MTLTexture?, _ verts: [Vertex], linear: Bool)
	{
		guard !verts.isEmpty else { return }
		let start = vertices.count
		vertices.append(contentsOf: verts)

		//Junta com o desenho anterior quando nada mudou entre eles
		if kind == .color, var last = draws.last, last.kind == .color, last.texture === texture,
		   last.scissor == scissor, last.stencilDepth == stencilDepth, last.linear == linear,
		   last.start + last.count == start
		{
			last.count += verts.count
			draws[draws.count - 1] = last
			return
		}
		draws.append(Draw(kind: kind, texture: texture, start: start, count: verts.count,
		                  scissor: scissor, stencilDepth: stencilDepth, linear: linear))
	}

	//Um retangulo em espaco local, transformado pela pilha
	private func appendQuad(texture: MTLTexture?, _ rect: CGRect, uv: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1),
	                        color: SGColor, opacity: Double, local: CGAffineTransform = .identity, linear: Bool = false)
	{
		let t = local.concatenating(stack.current)
		let p = [SGVector2D(Double(rect.minX), Double(rect.minY)), SGVector2D(Double(rect.maxX), Double(rect.minY)),
		         SGVector2D(Double(rect.maxX), Double(rect.maxY)), SGVector2D(Double(rect.minX), Double(rect.maxY))]
			.map { t.apply($0) }
		let uvs = [(Double(uv.minX), Double(uv.minY)), (Double(uv.maxX), Double(uv.minY)),
		           (Double(uv.maxX), Double(uv.maxY)), (Double(uv.minX), Double(uv.maxY))]
		appendDraw(kind: .color, texture: texture, quad(p, uvs, color: color, opacity: opacity), linear: linear)
	}

	// ---- texturas ---------------------------------------------------------------------

	private func texture(for image: SGImage) -> SGPagedTexture
	{
		let key = ObjectIdentifier(image)
		if let cached = textures[key] { return cached }
		let texture = SGPagedTexture(image.cgImage, limit: textureLimit) { [unowned self] in self.makeTexture($0) }
		textures[key] = texture
		return texture
	}

	//Para os testes: um limite pequeno divide uma imagem pequena
	func setTextureLimit(_ limit: Int)
	{
		textureLimit = limit
		clearCache()
	}

	//CGImage -> textura BGRA premultiplicada, linha 0 no topo
	private func makeTexture(_ cg: CGImage) -> MTLTexture?
	{
		let w = cg.width
		let h = cg.height
		guard w > 0, h > 0 else { return nil }
		var bytes = [UInt8](repeating: 0, count: w * h * 4)
		let ok: Bool = bytes.withUnsafeMutableBytes
		{
			raw in
			guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
			                          space: CGColorSpaceCreateDeviceRGB(),
			                          bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
			else
			{
				return false
			}
			//A memoria de um CGBitmapContext comeca pelo TOPO da imagem, como a
			//textura: desenhar a imagem inteira ja deixa a linha 0 no lugar
			ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
			return true
		}
		guard ok else { return nil }

		let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
		guard let texture = device.makeTexture(descriptor: d) else { return nil }
		texture.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: bytes, bytesPerRow: w * 4)
		return texture
	}

	public func clearCache()
	{
		textures.removeAll()
		textTextures.removeAll()
		textOrder.removeAll()
	}

	// ---- imagens -------------------------------------------------------------------------

	public func drawImage(_ texture: SGImage, source: CGRect, position: SGVector2D, anchor: SGVector2D,
	                      scale: SGVector2D, rotation: Double, flipX: Bool, flipY: Bool, opacity: Double, tint: SGColor?)
	{
		let bounds = imageBounds(source: source, position: position, anchor: anchor, scale: scale, rotation: rotation)
		guard isVisible(bounds) else { return }

		let w = Double(source.width)
		let h = Double(source.height)
		let local = CGAffineTransform.compose(x: position.x, y: position.y, rotation: rotation,
		                                      scaleX: scale.x * (flipX ? -1 : 1), scaleY: scale.y * (flipY ? -1 : 1))
		let t = local.concatenating(stack.current)
		appendImage(texture, source, CGRect(x: -anchor.x * w, y: -anchor.y * h, width: w, height: h), t,
		            color: tint ?? .white, opacity: opacity,
		            linear: samplesLinear(sourceSize: source.size, designSize: source.size, t))
	}

	public func drawImageRect(_ texture: SGImage, source: CGRect, destination: CGRect, opacity: Double)
	{
		guard isVisible(destination) else { return }
		let linear = samplesLinear(sourceSize: source.size, designSize: destination.size, stack.current)
		appendImage(texture, source, destination, stack.current, color: .white, opacity: opacity, linear: linear)
	}

	public func drawImageParallelogram(_ texture: SGImage, source: CGRect, origin: SGVector2D,
	                                   edge: SGVector2D, rise: SGVector2D, opacity: Double)
	{
		let bounds = CGRect.boundsOf([origin, origin + edge, origin + rise, origin + edge + rise])
		guard isVisible(bounds) else { return }
		let t = stack.current
		let linear = samplesLinear(sourceSize: source.size, designSize: CGSize(width: edge.length, height: rise.length), t)
		let start = t.apply(origin)
		appendImage(texture, source, origin: start, edge: t.apply(origin + edge) - start, rise: t.apply(origin + rise) - start,
		            color: .white, opacity: opacity, linear: linear)
	}

	// ---- formas ---------------------------------------------------------------------------

	public func drawRect(_ rect: CGRect, _ paint: SGPaint)
	{
		guard isVisible(rect) else { return }
		if paint.filled
		{
			appendQuad(texture: nil, rect, color: paint.color, opacity: 1)
		}
		else
		{
			let p = [SGVector2D(Double(rect.minX), Double(rect.minY)), SGVector2D(Double(rect.maxX), Double(rect.minY)),
			         SGVector2D(Double(rect.maxX), Double(rect.maxY)), SGVector2D(Double(rect.minX), Double(rect.maxY))]
			strokePath(p, closed: true, paint)
		}
	}

	public func drawCircle(center: SGVector2D, radius: Double, _ paint: SGPaint)
	{
		let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
		guard isVisible(rect), radius > 0 else { return }
		let segments = max(12, min(96, Int(radius / 2)))
		let t = stack.current
		var points: [SGVector2D] = []
		points.reserveCapacity(segments)
		for i in 0 ..< segments
		{
			let a = Double(i) / Double(segments) * 2 * Double.pi
			points.append(SGVector2D(center.x + cos(a) * radius, center.y + sin(a) * radius))
		}
		if paint.filled
		{
			appendDraw(kind: .color, texture: nil, fan(points.map { t.apply($0) }, color: paint.color, opacity: 1, u: 0, v: 0), linear: false)
		}
		else
		{
			strokePath(points, closed: true, paint)
		}
	}

	public func drawLine(from: SGVector2D, to: SGVector2D, _ paint: SGPaint)
	{
		guard isVisible(CGRect.boundsOf([from, to]).insetBy(dx: -paint.strokeWidth, dy: -paint.strokeWidth)) else { return }
		strokePath([from, to], closed: false, paint)
	}

	public func drawPolygon(_ points: [SGVector2D], _ paint: SGPaint)
	{
		guard points.count >= 2, isVisible(CGRect.boundsOf(points)) else { return }
		if paint.filled
		{
			let t = stack.current
			appendDraw(kind: .color, texture: nil, triangulate(points.map { t.apply($0) }, color: paint.color, opacity: 1), linear: false)
		}
		else
		{
			strokePath(points, closed: true, paint)
		}
	}

	//Cada segmento vira um quadrilatero da largura do traco (em espaco local)
	private func strokePath(_ points: [SGVector2D], closed: Bool, _ paint: SGPaint)
	{
		let t = stack.current
		let half = max(0.5, paint.strokeWidth) / 2
		var verts: [Vertex] = []
		let count = closed ? points.count : points.count - 1
		for i in 0 ..< count
		{
			let a = points[i]
			let b = points[(i + 1) % points.count]
			let d = (b - a).normalized
			let n = SGVector2D(-d.y, d.x) * half
			let p = [a + n, b + n, b - n, a - n].map { t.apply($0) }
			verts.append(contentsOf: quad(p, [(0, 0), (0, 0), (0, 0), (0, 0)], color: paint.color, opacity: 1))
		}
		appendDraw(kind: .color, texture: nil, verts, linear: false)
	}

	// ---- texto ----------------------------------------------------------------------------

	public func drawText(_ text: String, at position: SGVector2D, style: SGTextStyle)
	{
		guard !text.isEmpty, let viewport = viewport else { return }
		let metrics = SGText.measure(text, style: style)
		let dx: Double
		switch style.align
		{
		case .left: dx = 0
		case .center: dx = -metrics.width / 2
		case .right: dx = -metrics.width
		}
		let box = CGRect(x: position.x + dx, y: position.y, width: metrics.width, height: metrics.height)
		guard isVisible(box) else { return }

		//Rasteriza na escala do dispositivo, para o texto nao ficar borrado
		let rasterScale = max(0.25, viewport.scale * contentsScale)
		guard let entry = textTexture(text, style, scale: rasterScale) else { return }
		let w = Double(entry.texture.width) / rasterScale
		let h = Double(entry.texture.height) / rasterScale
		appendQuad(texture: entry.texture, CGRect(x: position.x + dx, y: position.y, width: w, height: h),
		           color: .white, opacity: 1, linear: true)
	}

	public func measureText(_ text: String, style: SGTextStyle) -> SGVector2D
	{
		let m = SGText.measure(text, style: style)
		return SGVector2D(m.width, m.height)
	}

	private func textTexture(_ text: String, _ style: SGTextStyle, scale: Double) -> TextEntry?
	{
		let key = TextKey(text: text, style: style, scale: Int((scale * 100).rounded()))
		if let cached = textTextures[key] { return cached }

		let metrics = SGText.measure(text, style: style)
		let w = max(1, Int((metrics.width * scale).rounded(.up)))
		let h = max(1, Int((metrics.height * scale).rounded(.up)))
		var bytes = [UInt8](repeating: 0, count: w * h * 4)
		let line = SGText.line(text, style: style)
		let ok: Bool = bytes.withUnsafeMutableBytes
		{
			raw in
			guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
			                          space: CGColorSpaceCreateDeviceRGB(),
			                          bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
			else
			{
				return false
			}
			//Contexto y-para-cima (memoria pelo topo): a linha de base fica a
			//"descent" do fundo, e os glifos saem em pe
			ctx.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
			ctx.textMatrix = .identity
			ctx.textPosition = CGPoint(x: 0, y: metrics.descent)
			CTLineDraw(line, ctx)
			return true
		}
		guard ok else { return nil }

		let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
		guard let texture = device.makeTexture(descriptor: d) else { return nil }
		texture.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: bytes, bytesPerRow: w * 4)

		if textTextures.count >= maxTextTextures, let oldest = textOrder.first
		{
			textTextures[oldest] = nil
			textOrder.removeFirst()
		}
		let entry = TextEntry(texture: texture, ascent: metrics.ascent, descent: metrics.descent)
		textTextures[key] = entry
		textOrder.append(key)
		return entry
	}
}

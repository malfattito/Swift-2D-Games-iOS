/***********************************************************************
*Name: SGTileMap / SGSpriteSheet / SGColorIndexedMapLoader
*Description: the grid of frame indices a tile layer draws (-1 is a hole),
*             read with wrapping in both directions and versioned so caches
*             know when it changed; the sprite sheet that names the frames
*             of a texture; and the loader that turns a colour-indexed
*             image (one pixel per cell) into a map, the format every level
*             of the Java game used.
*Author: Silvano Malfatti
************************************************************************/

import CoreGraphics
import Foundation

public struct SGCell: Hashable, CustomStringConvertible
{
	public let column: Int
	public let row: Int

	public init(_ column: Int, _ row: Int)
	{
		self.column = column
		self.row = row
	}

	public var description: String { return "(\(column), \(row))" }
}

//Um ator que declara a celula em que esta (decide a profundidade)
public protocol SGCellOccupant: AnyObject
{
	var cell: SGCell { get }
}

public final class SGTileMap
{
	public static let empty = -1

	public let columns: Int
	public let rows: Int
	private var cells: [Int]
	public private(set) var version = 0
	private var cachedMax: Int?

	public init(columns: Int, rows: Int, fill: Int = SGTileMap.empty)
	{
		self.columns = max(1, columns)
		self.rows = max(1, rows)
		cells = [Int](repeating: fill, count: self.columns * self.rows)
	}

	public convenience init(columns: Int, rows: Int, cells list: [Int])
	{
		self.init(columns: columns, rows: rows)
		if list.count == cells.count
		{
			cells = list
		}
	}

	public var count: Int { return cells.count }

	//Indice que da a volta no mapa (nunca negativo)
	public static func wrapIndex(_ index: Int, _ length: Int) -> Int
	{
		guard length > 0 else { return 0 }
		let rest = index % length
		return rest < 0 ? rest + length : rest
	}

	private func index(_ column: Int, _ row: Int) -> Int
	{
		return SGTileMap.wrapIndex(column, columns) + SGTileMap.wrapIndex(row, rows) * columns
	}

	public func get(_ column: Int, _ row: Int) -> Int
	{
		return cells[index(column, row)]
	}

	public func set(_ column: Int, _ row: Int, _ frame: Int)
	{
		cells[index(column, row)] = frame
		touch()
	}

	//Leitura direta por posicao linear (row * columns + column), sem checagem
	public func at(_ linear: Int) -> Int
	{
		return cells[linear]
	}

	public func isFilled(_ column: Int, _ row: Int) -> Bool
	{
		return get(column, row) != SGTileMap.empty
	}

	public func fillAll(_ frame: Int)
	{
		for i in 0 ..< cells.count { cells[i] = frame }
		touch()
	}

	public func fillRect(column: Int, row: Int, width: Int, height: Int, _ frame: Int)
	{
		for r in row ..< row + height
		{
			for c in column ..< column + width
			{
				cells[index(c, r)] = frame
			}
		}
		touch()
	}

	public func transposed() -> SGTileMap
	{
		let result = SGTileMap(columns: rows, rows: columns)
		for r in 0 ..< rows
		{
			for c in 0 ..< columns
			{
				result.set(r, c, get(c, r))
			}
		}
		return result
	}

	public var filledCount: Int { return cells.filter { $0 != SGTileMap.empty }.count }

	//O maior indice do mapa (a altura maxima, num mapa de elevacao), em cache
	public var maxValue: Int
	{
		if let cached = cachedMax { return cached }
		let max = cells.max() ?? SGTileMap.empty
		cachedMax = max
		return max
	}

	public var allCells: [Int] { return cells }

	private func touch()
	{
		version += 1
		cachedMax = nil
	}
}

public final class SGSpriteSheet
{
	public let texture: SGImage
	public let rows: Int
	public let columns: Int
	public let gutter: Int
	public let frameWidth: Double
	public let frameHeight: Double

	public init(_ texture: SGImage, rows: Int = 1, columns: Int = 1, gutter: Int = 0)
	{
		self.texture = texture
		self.rows = max(1, rows)
		self.columns = max(1, columns)
		self.gutter = max(0, gutter)
		frameWidth = Double(texture.imageWidth) / Double(self.columns) - Double(2 * self.gutter)
		frameHeight = Double(texture.imageHeight) / Double(self.rows) - Double(2 * self.gutter)
	}

	//Folha por tamanho de bloco (o tileset do Java: blocos de 32x32)
	public convenience init(_ texture: SGImage, blockWidth: Double, blockHeight: Double)
	{
		self.init(texture,
		          rows: max(1, Int(Double(texture.imageHeight) / max(1, blockHeight))),
		          columns: max(1, Int(Double(texture.imageWidth) / max(1, blockWidth))))
	}

	public var frameCount: Int { return rows * columns }

	public func frameRect(_ index: Int) -> CGRect
	{
		let clamped = min(max(0, index), frameCount - 1)
		let column = clamped % columns
		let row = clamped / columns
		let g = Double(gutter)
		return CGRect(x: g + Double(column) * (frameWidth + 2 * g), y: g + Double(row) * (frameHeight + 2 * g),
		              width: frameWidth, height: frameHeight)
	}
}

//Mapa a partir de uma imagem indexada por cores: um pixel por celula
public final class SGColorIndexedMapLoader
{
	public let palette: [Int: Int]

	public init(palette: [Int: Int])
	{
		self.palette = palette
	}

	public convenience init(_ entries: [SGColorIndex])
	{
		var palette: [Int: Int] = [:]
		for entry in entries { palette[entry.rgb] = entry.frameIndex }
		self.init(palette: palette)
	}

	public func load(_ image: SGImage) -> SGTileMap?
	{
		guard let pixels = image.readRGBA() else { return nil }
		let map = SGTileMap(columns: image.imageWidth, rows: image.imageHeight)
		for y in 0 ..< image.imageHeight
		{
			for x in 0 ..< image.imageWidth
			{
				let p = (y * image.imageWidth + x) * 4
				let rgb = (Int(pixels[p]) << 16) | (Int(pixels[p + 1]) << 8) | Int(pixels[p + 2])
				if let frame = palette[rgb]
				{
					map.set(x, y, frame)
				}
			}
		}
		return map
	}
}

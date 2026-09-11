/***********************************************************************
*Name: SGTiledMapLoader
*Description: reads the JSON export of the Tiled editor: the tile layers
*             (CSV data, gids made frame indices by the first tileset's
*             firstgid, 0 = empty) and the object layers (spawn points,
*             collision boxes, with their custom properties). A subset on
*             purpose: no compression, no flipped gids, one tileset. The
*             same subset the Dart engine will read, so a map serves both.
*Author: Silvano Malfatti
************************************************************************/

import Foundation

public struct SGTiledObject
{
	public let id: Int
	public let name: String
	public let type: String
	public let x: Double
	public let y: Double
	public let width: Double
	public let height: Double
	public let properties: [String: Any]

	public var bounds: SGAabb { return SGAabb(x, y, x + width, y + height) }
}

public struct SGTiledLayer
{
	public let name: String
	public let map: SGTileMap
	public let visible: Bool
	public let properties: [String: Any]
}

public struct SGTiledObjectLayer
{
	public let name: String
	public let objects: [SGTiledObject]
}

public struct SGTiledMap
{
	public let columns: Int
	public let rows: Int
	public let tileWidth: Int
	public let tileHeight: Int
	public let firstGid: Int
	public let tileLayers: [SGTiledLayer]
	public let objectLayers: [SGTiledObjectLayer]

	public func layer(named name: String) -> SGTiledLayer?
	{
		return tileLayers.first { $0.name == name }
	}

	public func objects(named name: String) -> [SGTiledObject]
	{
		return objectLayers.first { $0.name == name }?.objects ?? []
	}
}

public enum SGTiledMapLoader
{
	public enum LoadError: Error
	{
		case invalidJSON
		case missingField(String)
	}

	public static func load(_ url: URL) throws -> SGTiledMap
	{
		return try load(Data(contentsOf: url))
	}

	public static func load(_ data: Data) throws -> SGTiledMap
	{
		guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else
		{
			throw LoadError.invalidJSON
		}
		return try parse(root)
	}

	public static func parse(_ root: [String: Any]) throws -> SGTiledMap
	{
		guard let columns = root["width"] as? Int else { throw LoadError.missingField("width") }
		guard let rows = root["height"] as? Int else { throw LoadError.missingField("height") }
		let tileWidth = root["tilewidth"] as? Int ?? 0
		let tileHeight = root["tileheight"] as? Int ?? 0
		let tilesets = root["tilesets"] as? [[String: Any]] ?? []
		let firstGid = tilesets.first?["firstgid"] as? Int ?? 1

		var tileLayers: [SGTiledLayer] = []
		var objectLayers: [SGTiledObjectLayer] = []

		for layer in root["layers"] as? [[String: Any]] ?? []
		{
			let name = layer["name"] as? String ?? ""
			let type = layer["type"] as? String ?? ""
			let properties = parseProperties(layer["properties"])

			if type == "tilelayer", let data = layer["data"] as? [Int]
			{
				let width = layer["width"] as? Int ?? columns
				let height = layer["height"] as? Int ?? rows
				let map = SGTileMap(columns: width, rows: height)
				for (i, gid) in data.enumerated() where gid > 0 && i < width * height
				{
					map.set(i % width, i / width, gid - firstGid)
				}
				tileLayers.append(SGTiledLayer(name: name, map: map,
				                               visible: layer["visible"] as? Bool ?? true, properties: properties))
			}
			else if type == "objectgroup"
			{
				let objects = (layer["objects"] as? [[String: Any]] ?? []).map
				{
					obj -> SGTiledObject in
					SGTiledObject(id: obj["id"] as? Int ?? 0,
					              name: obj["name"] as? String ?? "",
					              type: (obj["type"] as? String) ?? (obj["class"] as? String) ?? "",
					              x: number(obj["x"]), y: number(obj["y"]),
					              width: number(obj["width"]), height: number(obj["height"]),
					              properties: parseProperties(obj["properties"]))
				}
				objectLayers.append(SGTiledObjectLayer(name: name, objects: objects))
			}
		}

		return SGTiledMap(columns: columns, rows: rows, tileWidth: tileWidth, tileHeight: tileHeight,
		                  firstGid: firstGid, tileLayers: tileLayers, objectLayers: objectLayers)
	}

	private static func number(_ value: Any?) -> Double
	{
		if let d = value as? Double { return d }
		if let i = value as? Int { return Double(i) }
		return 0
	}

	//As propriedades do Tiled sao uma lista de {name, type, value}
	private static func parseProperties(_ value: Any?) -> [String: Any]
	{
		var result: [String: Any] = [:]
		for prop in value as? [[String: Any]] ?? []
		{
			if let name = prop["name"] as? String, let v = prop["value"]
			{
				result[name] = v
			}
		}
		return result
	}
}

/***********************************************************************
*Name: SGKeyValueStore
*Description: persistence of small values (high score, options) behind a
*             protocol: an in-memory store for tests and one over
*             UserDefaults, namespaced so two games on the same defaults
*             do not collide.
*Author: Silvano Malfatti
************************************************************************/

import Foundation

public protocol SGKeyValueStore: AnyObject
{
	func string(_ key: String) -> String?
	func int(_ key: String) -> Int?
	func double(_ key: String) -> Double?
	func bool(_ key: String) -> Bool?
	func set(_ value: String, for key: String)
	func set(_ value: Int, for key: String)
	func set(_ value: Double, for key: String)
	func set(_ value: Bool, for key: String)
	func remove(_ key: String)
	func clear()
}

public final class SGMemoryKeyValueStore: SGKeyValueStore
{
	private var values: [String: Any] = [:]

	public init() {}

	public func string(_ key: String) -> String? { return values[key] as? String }
	public func int(_ key: String) -> Int? { return values[key] as? Int }
	public func double(_ key: String) -> Double? { return values[key] as? Double }
	public func bool(_ key: String) -> Bool? { return values[key] as? Bool }
	public func set(_ value: String, for key: String) { values[key] = value }
	public func set(_ value: Int, for key: String) { values[key] = value }
	public func set(_ value: Double, for key: String) { values[key] = value }
	public func set(_ value: Bool, for key: String) { values[key] = value }
	public func remove(_ key: String) { values[key] = nil }
	public func clear() { values.removeAll() }
}

public final class SGUserDefaultsStore: SGKeyValueStore
{
	private let defaults: UserDefaults
	private let namespace: String
	private var keys: Set<String> = []

	public init(namespace: String = "sgames2d", defaults: UserDefaults = .standard)
	{
		self.defaults = defaults
		self.namespace = namespace
	}

	private func full(_ key: String) -> String
	{
		return "\(namespace).\(key)"
	}

	public func string(_ key: String) -> String? { return defaults.string(forKey: full(key)) }
	public func int(_ key: String) -> Int? { return defaults.object(forKey: full(key)) == nil ? nil : defaults.integer(forKey: full(key)) }
	public func double(_ key: String) -> Double?
	{
		return defaults.object(forKey: full(key)) == nil ? nil : defaults.double(forKey: full(key))
	}
	public func bool(_ key: String) -> Bool? { return defaults.object(forKey: full(key)) == nil ? nil : defaults.bool(forKey: full(key)) }

	public func set(_ value: String, for key: String) { defaults.set(value, forKey: full(key)); keys.insert(key) }
	public func set(_ value: Int, for key: String) { defaults.set(value, forKey: full(key)); keys.insert(key) }
	public func set(_ value: Double, for key: String) { defaults.set(value, forKey: full(key)); keys.insert(key) }
	public func set(_ value: Bool, for key: String) { defaults.set(value, forKey: full(key)); keys.insert(key) }

	public func remove(_ key: String)
	{
		defaults.removeObject(forKey: full(key))
		keys.remove(key)
	}

	//So o que passou por este store (o UserDefaults nao lista por prefixo)
	public func clear()
	{
		for key in keys { defaults.removeObject(forKey: full(key)) }
		for key in defaults.dictionaryRepresentation().keys where key.hasPrefix(namespace + ".")
		{
			defaults.removeObject(forKey: key)
		}
		keys.removeAll()
	}
}

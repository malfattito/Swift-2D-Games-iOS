/***********************************************************************
*Name: SGSceneKey
*Description: a typed name for a scene. Replaces the registration index
*             of the Java engine (setCurrentLevel(2)), which forced scenes
*             to be registered in a fixed order and even duplicated to make
*             the numbers match.
*Author: Silvano Malfatti
************************************************************************/

import Foundation

public struct SGSceneKey: Hashable, CustomStringConvertible, ExpressibleByStringLiteral
{
	public let name: String

	public init(_ name: String)
	{
		self.name = name
	}

	public init(stringLiteral value: String)
	{
		name = value
	}

	public var description: String { return name }
}

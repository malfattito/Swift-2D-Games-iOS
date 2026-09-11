/***********************************************************************
*Name: SGHaptics
*Description: haptic feedback as a service the core asks for and a host
*             provides (UIKit feedback generators on iPhone). The default
*             does nothing, so a scene may call it anywhere.
*Author: Silvano Malfatti
************************************************************************/

import Foundation

public enum SGHapticKind
{
	case light, medium, heavy, selection, success, warning, error
}

public protocol SGHaptics: AnyObject
{
	var isEnabled: Bool { get set }
	func play(_ kind: SGHapticKind)
}

public final class SGNoopHaptics: SGHaptics
{
	public var isEnabled = false
	public private(set) var played: [SGHapticKind] = []

	public init() {}

	public func play(_ kind: SGHapticKind)
	{
		played.append(kind)
	}
}

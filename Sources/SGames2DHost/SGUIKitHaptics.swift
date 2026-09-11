/***********************************************************************
*Name: SGUIKitHaptics
*Description: haptic feedback through the UIKit feedback generators
*             (impact, selection, notification), prepared once. Respects
*             the system setting by construction. On platforms without
*             them (tvOS, macOS host build) it is a no-op.
*Author: Silvano Malfatti
************************************************************************/

import Foundation
import SGames2D
#if os(iOS)
import UIKit
#endif

public final class SGUIKitHaptics: SGHaptics
{
	public var isEnabled = true

	#if os(iOS)
	private let light = UIImpactFeedbackGenerator(style: .light)
	private let medium = UIImpactFeedbackGenerator(style: .medium)
	private let heavy = UIImpactFeedbackGenerator(style: .heavy)
	private let selection = UISelectionFeedbackGenerator()
	private let notification = UINotificationFeedbackGenerator()
	#endif

	public init()
	{
		#if os(iOS)
		light.prepare()
		medium.prepare()
		heavy.prepare()
		#endif
	}

	public func play(_ kind: SGHapticKind)
	{
		guard isEnabled else { return }
		#if os(iOS)
		switch kind
		{
		case .light: light.impactOccurred()
		case .medium: medium.impactOccurred()
		case .heavy: heavy.impactOccurred()
		case .selection: selection.selectionChanged()
		case .success: notification.notificationOccurred(.success)
		case .warning: notification.notificationOccurred(.warning)
		case .error: notification.notificationOccurred(.error)
		}
		#endif
	}
}

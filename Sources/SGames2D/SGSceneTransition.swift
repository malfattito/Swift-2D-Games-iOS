/***********************************************************************
*Name: SGSceneTransition
*Description: how a scene change looks. `fade` darkens the screen over the
*             first half of the duration (the old scene keeps running), the
*             switch happens at full cover once the new scene is loaded,
*             and the second half reveals it. The engine draws the cover in
*             the HUD pass from SGSceneManager.overlayAlpha.
*Author: Silvano Malfatti
************************************************************************/

import Foundation

public enum SGSceneTransition: Equatable
{
	case none
	case fade(duration: TimeInterval, color: SGColor = .black)

	public var duration: TimeInterval
	{
		switch self
		{
		case .none: return 0
		case .fade(let duration, _): return max(0, duration)
		}
	}

	public var color: SGColor
	{
		switch self
		{
		case .none: return .black
		case .fade(_, let color): return color
		}
	}
}

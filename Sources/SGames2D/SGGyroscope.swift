/***********************************************************************
*Name: SGGyroscope
*Description: device gyroscope: rotation rate (rad/s) on the three axes. Wraps
*             CoreMotion. Complements SGAccelerometer when a game needs angular
*             velocity (spin) rather than tilt.
*
*             Like SGAccelerometer, the class exists on every platform so the
*             shared code compiles on macOS; there it reads zero. Real data only
*             on iOS.
*Author: Silvano Malfatti
************************************************************************/

import Foundation
#if os(iOS)
import CoreMotion
#endif

public final class SGGyroscope
{
	#if os(iOS)
	private let manager = CMMotionManager()
	#endif

	private let lock = NSLock()
	private var x = 0.0
	private var y = 0.0
	private var z = 0.0

	public init() {}

	public func start(updatesPerSecond: Double = 60)
	{
		#if os(iOS)
		guard manager.isGyroAvailable else { return }
		manager.gyroUpdateInterval = 1.0 / max(1.0, updatesPerSecond)
		manager.startGyroUpdates(to: OperationQueue.main)
		{
			[weak self] data, _ in
			guard let self = self, let r = data?.rotationRate else { return }
			self.lock.lock()
			self.x = r.x; self.y = r.y; self.z = r.z
			self.lock.unlock()
		}
		#endif
	}

	public func stop()
	{
		#if os(iOS)
		manager.stopGyroUpdates()
		#endif
	}

	public func getX() -> Double { lock.lock(); defer { lock.unlock() }; return x }
	public func getY() -> Double { lock.lock(); defer { lock.unlock() }; return y }
	public func getZ() -> Double { lock.lock(); defer { lock.unlock() }; return z }
}

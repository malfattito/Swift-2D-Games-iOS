/***********************************************************************
*Name: SGAccelerometer
*Description: device accelerometer, in G units, on the three axes. Wraps
*             CoreMotion. The x/y/z read the raw acceleration (gravity + user
*             movement); with the device roughly still, that is the tilt. Used by
*             the game to steer the plane by tilting the phone.
*
*             The class exists on every platform so the shared game code compiles
*             on macOS too; there it is simply a no-op that reads zero (Macs have
*             no accelerometer). Real data only on iOS.
*Author: Silvano Malfatti
************************************************************************/

import Foundation
#if os(iOS)
import CoreMotion
#endif

public final class SGAccelerometer
{
	#if os(iOS)
	private let manager = CMMotionManager()
	#endif

	private let lock = NSLock()
	private var x = 0.0
	private var y = 0.0
	private var z = 0.0

	public init() {}

	/***********************************************************
	*Name: start / stop
	*Description: begin or end accelerometer updates. Safe to call when the
	*             sensor is missing (simulator, macOS): stays at zero.
	************************************************************/
	public func start(updatesPerSecond: Double = 60)
	{
		#if os(iOS)
		guard manager.isAccelerometerAvailable else { return }
		manager.accelerometerUpdateInterval = 1.0 / max(1.0, updatesPerSecond)
		manager.startAccelerometerUpdates(to: OperationQueue.main)
		{
			[weak self] data, _ in
			guard let self = self, let a = data?.acceleration else { return }
			self.lock.lock()
			self.x = a.x; self.y = a.y; self.z = a.z
			self.lock.unlock()
		}
		#endif
	}

	public func stop()
	{
		#if os(iOS)
		manager.stopAccelerometerUpdates()
		#endif
	}

	public func getX() -> Double { lock.lock(); defer { lock.unlock() }; return x }
	public func getY() -> Double { lock.lock(); defer { lock.unlock() }; return y }
	public func getZ() -> Double { lock.lock(); defer { lock.unlock() }; return z }
}

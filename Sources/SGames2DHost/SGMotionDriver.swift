/***********************************************************************
*Name: SGMotionDriver
*Description: reads CoreMotion (accelerometer and gyroscope) on iOS and
*             writes the values into the engine's SGAccelerometer and
*             SGGyroscope holders. The host starts it before the engine and
*             stops it when the app goes to the background. On platforms
*             without CoreMotion (macOS host build) it is a no-op.
*Author: Silvano Malfatti
************************************************************************/

import Foundation
import SGames2D
#if os(iOS)
import CoreMotion
#endif

public final class SGMotionDriver
{
	#if os(iOS)
	private let manager = CMMotionManager()
	#endif

	private let accelerometer: SGAccelerometer
	private let gyroscope: SGGyroscope

	public init(accelerometer: SGAccelerometer, gyroscope: SGGyroscope)
	{
		self.accelerometer = accelerometer
		self.gyroscope = gyroscope
	}

	public convenience init(engine: SGEngine)
	{
		self.init(accelerometer: engine.accelerometer, gyroscope: engine.gyroscope)
	}

	/***********************************************************
	*Name: start
	*Description: begins the updates, delivered on the main queue. Call from
	*             the main thread.
	*Parameters: Double (updates per second)
	*Return: none
	************************************************************/
	public func start(updatesPerSecond: Double = 60)
	{
		#if os(iOS)
		let interval = 1.0 / max(1.0, updatesPerSecond)

		if manager.isAccelerometerAvailable
		{
			manager.accelerometerUpdateInterval = interval
			manager.startAccelerometerUpdates(to: OperationQueue.main)
			{
				[accelerometer] data, _ in
				guard let a = data?.acceleration else { return }
				accelerometer.update(a.x, a.y, a.z)
			}
		}

		if manager.isGyroAvailable
		{
			manager.gyroUpdateInterval = interval
			manager.startGyroUpdates(to: OperationQueue.main)
			{
				[gyroscope] data, _ in
				guard let r = data?.rotationRate else { return }
				gyroscope.update(r.x, r.y, r.z)
			}
		}
		#endif
	}

	public func stop()
	{
		#if os(iOS)
		manager.stopAccelerometerUpdates()
		manager.stopGyroUpdates()
		#endif
		accelerometer.reset()
		gyroscope.reset()
	}
}

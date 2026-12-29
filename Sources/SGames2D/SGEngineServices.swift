/***********************************************************************
*Name: SGEngineServices
*Description: what the engine needs from the platform, injected at
*             construction: textures, audio, persistence, haptics, the
*             clock and the sensors. Every field has a working default (the CoreGraphics
*             asset service, AVFoundation audio, UserDefaults, no haptics or sensors,
*             the system clock); tests swap in memory stores and manual
*             clocks. Scenes reach them through engine.services or the
*             SGLevel shortcuts.
*Author: Silvano Malfatti
************************************************************************/

import Foundation

public final class SGEngineServices
{
	public var assets: SGAssetService
	public var audio: SGAudioService
	public var storage: SGKeyValueStore
	public var haptics: SGHaptics
	public var clock: SGClock
	public var sensors: SGSensorService

	public init(assets: SGAssetService = SGImageAssetService.default,
	            audio: SGAudioService = SGAVAudioService.default,
	            storage: SGKeyValueStore = SGUserDefaultsStore(),
	            haptics: SGHaptics = SGNoopHaptics(),
	            clock: SGClock = SGSystemClock(),
	            sensors: SGSensorService = SGNoopSensors())
	{
		self.assets = assets
		self.audio = audio
		self.storage = storage
		self.haptics = haptics
		self.clock = clock
		self.sensors = sensors
	}
}

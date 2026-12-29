/***********************************************************************
*Name: SGVoice
*Description: the handle of one loose voice: a copy of a sound playing with
*             a volume, a side and a pitch of its own, whatever the sound
*             that created it or its other copies do. It is what positional
*             sound is made of: the same engine loop heard from three cars at
*             once, each at its distance and on its side. Touching a voice
*             that already ended does nothing.
*Author: Silvano Malfatti
************************************************************************/

import Foundation

public final class SGVoice
{
	private let mixer: SGAudioMixer
	private let id: UInt64

	//0 a 100, como em SGSoundEffect
	public private(set) var volume: Float
	//-1 todo a esquerda, 0 no meio, 1 todo a direita
	public private(set) var pan: Float
	public private(set) var rate: Double

	init(mixer: SGAudioMixer, id: UInt64, volume: Float, pan: Float, rate: Double)
	{
		self.mixer = mixer
		self.id = id
		self.volume = volume
		self.pan = pan
		self.rate = rate
	}

	public var isPlaying: Bool { return mixer.isPlaying(id) }

	public func setVolume(_ percent: Float)
	{
		volume = min(100, max(0, percent))
		mixer.setVoice(id, level: volume / 100, pan: pan)
	}

	public func setPan(_ value: Float)
	{
		pan = min(1, max(-1, value))
		mixer.setVoice(id, level: volume / 100, pan: pan)
	}

	//O tom: 1 e a altura em que o arquivo foi escrito, 2 uma oitava acima
	public func setRate(_ value: Double)
	{
		rate = SGAudioMixer.clampRate(value)
		mixer.setVoice(id, rate: rate)
	}

	public func stop()
	{
		mixer.stopVoice(id)
	}
}

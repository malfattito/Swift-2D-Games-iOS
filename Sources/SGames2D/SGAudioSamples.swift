/***********************************************************************
*Name: SGAudioSamples
*Description: a sound decoded once into memory, in the one format the mixer
*             adds up: 16-bit stereo at 44100 Hz. A mono file goes to both
*             sides, anything beyond two channels is cut to the first two,
*             another rate is resampled by linear interpolation. Immutable
*             after decode, so the audio thread reads it without a lock;
*             decode may run on any thread.
*Author: Silvano Malfatti
************************************************************************/

import AVFoundation
import Foundation

public final class SGAudioSamples
{
	public static let rate = 44100.0

	//Intercalado: esquerda, direita, esquerda...
	let data: UnsafeMutablePointer<Int16>
	public let frames: Int

	public var duration: TimeInterval { return Double(frames) / SGAudioSamples.rate }

	init(frames: Int, fill: (Int) -> (Int16, Int16))
	{
		self.frames = max(1, frames)
		data = .allocate(capacity: self.frames * 2)
		data.initialize(repeating: 0, count: self.frames * 2)
		for frame in 0 ..< frames
		{
			let value = fill(frame)
			data[frame * 2] = value.0
			data[frame * 2 + 1] = value.1
		}
	}

	deinit
	{
		data.deallocate()
	}

	/***********************************************************
	*Name: decode
	*Description: reads a whole file (WAV, MP3, AAC...). nil, with the reason
	*             in the log, when it cannot be read: the game goes on mute.
	*Parameters: URL
	*Return: SGAudioSamples?
	************************************************************/
	public static func decode(_ url: URL) -> SGAudioSamples?
	{
		do
		{
			let file = try AVAudioFile(forReading: url)
			let format = file.processingFormat
			let chunk: AVAudioFrameCount = 65536
			guard file.length > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunk) else
			{
				SGLog.warning("SGAudioSamples: \(url.lastPathComponent) sem amostras")
				return nil
			}

			//Uma leitura pode devolver menos do que se pediu sem ser o fim:
			//le-se ate acabar, ou o som sai cortado
			var left: [Float] = []
			var right: [Float] = []
			left.reserveCapacity(Int(file.length))
			right.reserveCapacity(Int(file.length))
			while file.framePosition < file.length
			{
				try file.read(into: buffer, frameCount: chunk)
				guard let channels = buffer.floatChannelData, buffer.frameLength > 0 else { break }
				let count = Int(buffer.frameLength)
				left.append(contentsOf: UnsafeBufferPointer(start: channels[0], count: count))
				right.append(contentsOf: UnsafeBufferPointer(start: channels[format.channelCount > 1 ? 1 : 0], count: count))
			}
			guard !left.isEmpty else { return nil }
			return resampled(left, right, count: left.count, rate: format.sampleRate)
		}
		catch
		{
			SGLog.warning("SGAudioSamples: nao foi possivel ler \(url.lastPathComponent): \(error.localizedDescription)")
			return nil
		}
	}

	static func resampled(_ left: UnsafePointer<Float>, _ right: UnsafePointer<Float>, count: Int, rate source: Double) -> SGAudioSamples
	{
		func word(_ value: Double) -> Int16
		{
			return Int16(min(32767, max(-32768, (value * 32767).rounded())))
		}

		let step = source / rate
		return SGAudioSamples(frames: Int(Double(count) / step))
		{
			frame in
			let at = Double(frame) * step
			let before = min(count - 1, Int(at))
			let after = min(count - 1, before + 1)
			let part = at - Double(before)
			return (word(Double(left[before]) * (1 - part) + Double(left[after]) * part),
			        word(Double(right[before]) * (1 - part) + Double(right[after]) * part))
		}
	}
}

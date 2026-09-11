/***********************************************************************
*Name: SGAudioSession
*Description: configures the app's audio session on iOS/tvOS. Without it the
*             behaviour under the ring/silent switch and during a phone call
*             is undefined. Category .ambient: the game respects the silent
*             switch and mixes with the user's own music. Interruptions pause
*             every engine sound and bring it back when the system says so.
*             macOS has no AVAudioSession; there this is a no-op.
*Author: Silvano Malfatti
************************************************************************/

import Foundation
import SGames2D
#if os(iOS) || os(tvOS)
import AVFoundation
#endif

public enum SGAudioSession
{
	#if os(iOS) || os(tvOS)
	private static var observer: NSObjectProtocol?
	#endif

	/***********************************************************
	*Name: configure
	*Description: call once, from the main thread, before the engine starts.
	*Parameters: none
	*Return: none
	************************************************************/
	public static func configure()
	{
		#if os(iOS) || os(tvOS)
		let session = AVAudioSession.sharedInstance()

		do
		{
			try session.setCategory(.ambient, mode: .default, options: [])
			try session.setActive(true)
		}
		catch
		{
			SGLog.warning("SGAudioSession: nao foi possivel configurar a sessao de audio: \(error)")
		}

		if observer == nil
		{
			observer = NotificationCenter.default.addObserver(
				forName: AVAudioSession.interruptionNotification, object: session, queue: .main)
			{
				note in handleInterruption(note)
			}
		}
		#endif
	}

	#if os(iOS) || os(tvOS)
	private static func handleInterruption(_ note: Notification)
	{
		guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
		      let type = AVAudioSession.InterruptionType(rawValue: raw)
		else
		{
			return
		}

		switch type
		{
		case .began:
			SGSoundManager.pauseAll()

		case .ended:
			let rawOptions = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
			let options = AVAudioSession.InterruptionOptions(rawValue: rawOptions)
			try? AVAudioSession.sharedInstance().setActive(true)

			//Sem shouldResume o sistema pede silencio (o usuario atendeu a
			//ligacao): fecha a pausa sem voltar a tocar
			SGSoundManager.resumeAll(resumePlayback: options.contains(.shouldResume))

		@unknown default:
			break
		}
	}
	#endif
}

import AVFoundation
import OSLog
import UIKit

/// Turns the audio session on while something plays and lets other apps resume afterwards.
final class PlayerAudioSession {
    private let session = AVAudioSession.sharedInstance()
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Zapp", category: "AudioSession")
    private var isActive = false

    /// Without it the silent switch mutes videos, and nothing plays in the background or the small window.
    private func configure() {
        let options: AVAudioSession.CategoryOptions = [.allowAirPlay, .allowBluetoothA2DP]
        do {
            try session.setCategory(.playback, mode: .moviePlayback, policy: .longFormVideo, options: options)
        } catch {
            logger.error("Long-form audio route not available, falling back: \(String(describing: error))")
            do {
                try session.setCategory(.playback, mode: .moviePlayback, options: options)
            } catch {
                logger.error("Failed to set audio session category: \(String(describing: error))")
            }
        }
    }

    func activate() {
        guard !isActive else { return }
        configure()
        do {
            try session.setActive(true)
            isActive = true
            UIApplication.shared.beginReceivingRemoteControlEvents()
        } catch {
            logger.error("Failed to activate audio session: \(String(describing: error))")
        }
    }

    func deactivate() {
        guard isActive else { return }
        do {
            try session.setActive(false, options: .notifyOthersOnDeactivation)
        } catch {
            logger.error("Failed to deactivate audio session: \(String(describing: error))")
        }
        isActive = false
        UIApplication.shared.endReceivingRemoteControlEvents()
    }
}

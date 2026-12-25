import AVFoundation
import Combine
import MediaPlayer
import UIKit

/// Lock screen, headphones, calls and everything else the system tells the player.
extension VideoPlayerManager {
    func observeSystem() {
        observe(AVAudioSession.routeChangeNotification) { manager, notification in
            let reason = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            // Headphones were unplugged, nobody wants to hear the video on the speaker then
            if reason == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue { manager.pause() }
        }
        observe(AVAudioSession.interruptionNotification) { $0.audioInterrupted($1) }
        observe(AVPlayer.rateDidChangeNotification) { manager, notification in
            let reason = notification.userInfo?[AVPlayer.rateDidChangeReasonKey] as? AVPlayer.RateDidChangeReason
            // Can come before the notification about the interruption
            if notification.object as? AVPlayer === manager.player, reason == .audioSessionInterrupted {
                manager.resumesAfterInterruption = true
            }
        }
        observe(AVPlayerItem.failedToPlayToEndTimeNotification) { manager, notification in
            guard notification.object as? AVPlayerItem === manager.player.currentItem else { return }
            // Only a playing video can break off
            manager.isPlaying = true
            manager.loadingFailed(notification.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? any Error)
        }
        observe(AVPlayerItem.didPlayToEndTimeNotification) { manager, notification in
            if notification.object as? AVPlayerItem === manager.player.currentItem { manager.videoEnded() }
        }
        // At once, the app has no time left afterwards
        for name in [UIApplication.didEnterBackgroundNotification, UIApplication.willTerminateNotification] {
            NotificationCenter.default.publisher(for: name)
                .sink { [weak self] _ in self?.savePosition() }
                .store(in: &subscriptions)
        }
        addRemoteCommands()
    }

    func observe(_ name: Notification.Name, action: @escaping (VideoPlayerManager, Notification) -> Void) {
        NotificationCenter.default.publisher(for: name)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] notification in
                if let self, source != nil { action(self, notification) }
            }
            .store(in: &subscriptions)
    }

    private func audioInterrupted(_ notification: Notification) {
        let type = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
        if type == AVAudioSession.InterruptionType.began.rawValue {
            guard isPlaying else { return }
            pause()
            resumesAfterInterruption = true
        } else {
            let options = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            // A video that was paused before stays paused
            let resumes = resumesAfterInterruption && AVAudioSession.InterruptionOptions(rawValue: options).contains(.shouldResume)
            resumesAfterInterruption = false
            if resumes { play() }
        }
    }

    // MARK: Lock screen

    private func addRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        add(center.playCommand) { manager, _ in manager.play() }
        add(center.pauseCommand) { manager, _ in manager.pause() }
        add(center.togglePlayPauseCommand) { manager, _ in manager.togglePlayPause() }
        add(center.skipForwardCommand) { manager, _ in manager.skipForward() }
        add(center.skipBackwardCommand) { manager, _ in manager.skipBackward() }
        add(center.changePlaybackPositionCommand) { manager, event in
            if let event = event as? MPChangePlaybackPositionCommandEvent { manager.seek(to: event.positionTime) }
        }
    }

    private func add(_ command: MPRemoteCommand, action: @escaping (VideoPlayerManager, MPRemoteCommandEvent) -> Void) {
        command.addTarget { [weak self] event in
            guard let self, source != nil else { return .noActionableNowPlayingItem }
            action(self, event)
            return .success
        }
    }

    func updateNowPlayingInfo() {
        let center = MPRemoteCommandCenter.shared()
        for command in [center.skipForwardCommand, center.skipBackwardCommand] {
            command.preferredIntervals = [NSNumber(value: skipLength)]
            command.isEnabled = canSeek
        }
        center.changePlaybackPositionCommand.isEnabled = canSeek && !isLive

        guard let source else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [
            MPNowPlayingInfoPropertyPlaybackRate: phase == .ready && isPlaying ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyIsLiveStream: isLive
        ]
        switch source {
        case .live(let channel):
            info[MPMediaItemPropertyTitle] = channel.name
            info[MPMediaItemPropertyArtist] = channel.subtitle ?? String(localized: "nav_live")
        case .show(let show, _):
            info[MPMediaItemPropertyTitle] = show.titleBesideSeries
            info[MPMediaItemPropertyArtist] = show.topic
            info[MPMediaItemPropertyAlbumTitle] = show.channel
            info[MPMediaItemPropertyPlaybackDuration] = duration
            info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = currentTime
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}

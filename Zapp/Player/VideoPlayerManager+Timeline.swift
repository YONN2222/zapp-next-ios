import AVFoundation

/// Positions in videos and in the time window of live streams.
extension VideoPlayerManager {
    static let liveEdgeTolerance: TimeInterval = 7

    var isLive: Bool { source?.channel != nil }

    /// The times that can be played, nil for live streams without a window.
    var seekRange: ClosedRange<TimeInterval>? {
        if isLive { return liveWindow }
        return duration > 0 ? 0...duration : nil
    }

    var canSeek: Bool { seekRange != nil }

    var isAtLiveEdge: Bool {
        guard let seekRange else { return true }
        return seekRange.upperBound - currentTime <= Self.liveEdgeTolerance
    }

    /// Seconds of one jump, chosen in the settings.
    var skipLength: Int { AppSettings.shared.skipLength.rawValue }

    func skipForward() {
        skip(by: skipLength)
    }

    func skipBackward() {
        skip(by: -skipLength)
    }

    private func skip(by seconds: Int) {
        guard let seekRange else { return }
        seek(to: min(max(currentTime + TimeInterval(seconds), seekRange.lowerBound), seekRange.upperBound))
    }

    func seekToLiveEdge() {
        guard isLive, let seekRange else { return }
        // Two seconds behind, so there is something to play
        seek(to: max(seekRange.lowerBound, seekRange.upperBound - 2))
        if !isPlaying { play() }
    }

    func updateLiveWindow() {
        let window = player.currentItem?.seekableTimeRanges.last?.timeRangeValue
        guard let window, window.start.isNumeric, window.duration.isNumeric, window.duration.seconds > 1 else {
            liveWindow = nil
            return
        }
        liveWindow = window.start.seconds...window.end.seconds
    }
}

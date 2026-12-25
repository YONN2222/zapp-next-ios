import AVFoundation
import Combine
import OSLog

/// Loads the current source, and again when something goes wrong.
extension VideoPlayerManager {
    private static let maximumAttempts = 3

    /// Also for another quality or version, at the same position.
    func load() {
        guard let source else { return }
        loadTask?.cancel()
        seekTarget = nil
        resumesWhenConnected = false
        phase = .loading
        // Nothing streams over mobile data without the consent of the viewer
        if source.file == nil, NetworkMonitor.shared.connectionType == .cellular, !mayUseMobileData {
            player.replaceCurrentItem(with: nil)
            asksForMobileData = true
            return
        }
        guard let address else {
            fail()
            return
        }

        audioSession.activate()
        // The connection can also change while the video plays
        let asset = AVURLAsset(url: address, options: [AVURLAssetAllowsCellularAccessKey: mayUseMobileData])
        let item = AVPlayerItem(asset: asset)
        item.preferredForwardBufferDuration = secondsLoadedAhead
        item.preferredPeakBitRate = maximumBitRate
        item.canUseNetworkResourcesForLiveStreamingWhilePaused = true
        player.replaceCurrentItem(with: item)
        if !isLive, currentTime > 0 {
            player.seek(to: CMTime(seconds: currentTime, preferredTimescale: 600))
        }
        languages.prepare(item)
        waitForVideo()
        if isPlaying { player.play() }
        updateNowPlayingInfo()
    }

    private var address: URL? {
        switch source {
        case .live(let channel): channel.streamUrl
        case .show(_, let file?): file
        case .show: playedShow?.playbackUrl(for: quality)
        case nil: nil
        }
    }

    /// The show with the addresses of the version the viewer picked.
    private var playedShow: MediathekShow? {
        guard let show = source?.show else { return nil }
        return languages.pickedVersion.map(show.playing) ?? show
    }

    // MARK: Phase

    func observePlayer() {
        let status = player.publisher(for: \.currentItem?.status).map { _ in }
        let playing = player.publisher(for: \.timeControlStatus).map { _ in }
        status.merge(with: playing)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.updatePhase() }
            .store(in: &subscriptions)

        NetworkMonitor.shared.$connectionType
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.connectionChanged() }
            .store(in: &subscriptions)
    }

    func connectionChanged() {
        player.currentItem?.preferredForwardBufferDuration = secondsLoadedAhead
        if resumesWhenConnected, hasConnection() { retry() }
    }

    private func updatePhase() {
        guard phase == .loading || phase == .ready, let item = player.currentItem else { return }
        if item.status == .failed {
            loadingFailed(item.error)
        } else if item.status == .readyToPlay, player.timeControlStatus != .waitingToPlayAtSpecifiedRate {
            becomeReady(item)
        } else if phase == .ready {
            // Most jumps only take a moment, that is no reason to show a ring
            loadTask?.cancel()
            loadTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(0.5))
                guard !Task.isCancelled, let self else { return }
                phase = .loading
                waitForVideo()
            }
        }
    }

    private func becomeReady(_ item: AVPlayerItem) {
        loadTask?.cancel()
        failedAttempts = 0
        if item.duration.seconds.isFinite { duration = item.duration.seconds }
        if isLive { updateLiveWindow() }
        if let liveDelay, let liveWindow {
            self.liveDelay = nil
            seek(to: max(liveWindow.lowerBound, liveWindow.upperBound - liveDelay))
        }
        phase = .ready
        // The small window and the end of the video pause without asking us
        if isPlaying, player.timeControlStatus == .paused { savePosition() }
        isPlaying = player.timeControlStatus == .playing
        updateNowPlayingInfo()
    }

    private func waitForVideo() {
        guard source?.file == nil else { return }
        loadTask?.cancel()
        loadTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(10))
            if !Task.isCancelled { self?.loadingFailed(URLError(.timedOut)) }
        }
    }

    // MARK: Failures

    /// Tries it a few times more before the viewer hears of it.
    func loadingFailed(_ error: (any Error)?) {
        logger.error("Playback failed: \(String(describing: error))")
        if isLive, let liveWindow, !isAtLiveEdge { liveDelay = liveWindow.upperBound - currentTime }
        player.replaceCurrentItem(with: nil)
        // Nobody waits for a broken stream if another broadcaster has the same video
        let attempts = replacement?.hasOther == true && hasConnection() ? 1 : Self.maximumAttempts
        guard source?.file == nil, failedAttempts < attempts else {
            replaceShow({ await $0.next() }, otherwise: fail)
            return
        }
        failedAttempts += 1
        phase = .loading
        loadTask?.cancel()
        loadTask = Task { [weak self, failedAttempts] in
            try? await Task.sleep(for: .seconds(min(4, pow(1.5, Double(failedAttempts)))))
            if !Task.isCancelled { self?.load() }
        }
    }

    private func fail() {
        loadTask?.cancel()
        phase = .failed
        resumesWhenConnected = isPlaying && source?.file == nil && !hasConnection()
        isPlaying = false
        updateNowPlayingInfo()
    }

    /// The viewer asked for another attempt. The address can have expired in the meantime.
    func retry() {
        failedAttempts = 0
        isPlaying = true
        replaceShow({ await $0.fresh() }, otherwise: load)
    }

    /// Plays the same video from another address, at the same position.
    private func replaceShow(_ find: @escaping (Replacement) async -> MediathekShow?, otherwise: @escaping () -> Void) {
        guard let replacement else { return otherwise() }
        savePosition()
        phase = .loading
        loadTask?.cancel()
        loadTask = Task { [weak self] in
            let show = await find(replacement)
            guard !Task.isCancelled, let self else { return }
            guard let show else { return otherwise() }
            source = .show(show)
            failedAttempts = 0
            languages.reset(for: show)
            quality = AppSettings.shared.preferredQuality(available: availableQualities)
            load()
        }
    }

    // MARK: Quality

    /// Empty if there is nothing to choose.
    var availableQualities: [MediathekShow.Quality] {
        switch source {
        case .live: MediathekShow.Quality.allCases
        case .show(_, nil): playedShow?.playbackQualities ?? []
        case .show, nil: []
        }
    }

    func changeQuality(_ quality: MediathekShow.Quality) {
        self.quality = quality
        if isLive || playedShow?.adaptiveUrl != nil {
            player.currentItem?.preferredPeakBitRate = maximumBitRate
        } else {
            // Every quality is a file of its own
            load()
        }
    }

    /// 0 means no limit.
    private var maximumBitRate: Double {
        switch quality {
        case .low: 700_000
        case .medium: 1_800_000
        case .high: isLive ? 3_000_000 : 0
        }
    }

    private var secondsLoadedAhead: TimeInterval {
        if isLive { return 8 }
        return switch NetworkMonitor.shared.connectionType {
        case .wifi, .wired: 120
        case .cellular: 30
        case .none: 60
        }
    }

    // MARK: Mobile data

    private var mayUseMobileData: Bool {
        AppSettings.shared.mobileData == .always || allowsMobileDataOnce
    }

    func allowMobileData(always: Bool) {
        allowsMobileDataOnce = true
        if always {
            AppSettings.shared.mobileData = .always
            AppSettings.shared.streamQualityCellular = .medium
        }
        asksForMobileData = false
        load()
    }
}

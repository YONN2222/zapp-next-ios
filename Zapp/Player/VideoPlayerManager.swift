import AVFoundation
import Combine
import OSLog

/// Plays one video or channel at a time, also in the background.
final class VideoPlayerManager: ObservableObject {
    enum Phase {
        case closed, loading, ready, failed
    }

    static let shared = VideoPlayerManager()

    let player = AVPlayer()
    let languages = PlayerLanguages()
    @Published var source: PlaybackSource?
    @Published var phase = Phase.closed
    /// What the viewer wants, also while the video is still loading.
    @Published var isPlaying = false
    @Published var currentTime: TimeInterval = 0
    @Published var duration: TimeInterval = 0
    /// The times of a live stream that can be played.
    @Published var liveWindow: ClosedRange<TimeInterval>?
    @Published var quality = MediathekShow.Quality.high
    @Published var asksForMobileData = false
    @Published private(set) var sleepTimerEnd: Date?
    @Published var nextEpisode: NextEpisode?
    /// Other addresses of the open video. Nil for channels and videos of the classic search.
    var replacement: Replacement?

    let logger = Logger(subsystem: "com.yonn2222.Zapp", category: "VideoPlayer")
    let audioSession = PlayerAudioSession()
    var subscriptions = Set<AnyCancellable>()
    var resumesAfterInterruption = false
    /// Until the player is closed.
    var allowsMobileDataOnce = false
    /// How far behind the live picture the viewer was before the stream had to be loaded again.
    var liveDelay: TimeInterval?
    var failedAttempts = 0
    /// The missing connection has ended what the viewer still wants to watch.
    var resumesWhenConnected = false
    var hasConnection: () -> Bool = { NetworkMonitor.shared.hasConnection }
    /// Ends a load that takes too long, or waits for the next attempt.
    var loadTask: Task<Void, Never>?
    /// Where the player jumps to. It reports the old time until it is there.
    var seekTarget: TimeInterval?
    var isInSmallWindow = false { didSet { updateSubtitles() } }
    private var isOnOtherScreen = false { didSet { updateSubtitles() } }
    private var savedTime: TimeInterval = 0
    private var timeObserver: Any?
    private var sleepTask: Task<Void, Never>?

    init() {
        // The sound goes on when the app is in the background
        player.audiovisualBackgroundPlaybackPolicy = .continuesIfPossible
        player.appliesMediaSelectionCriteriaAutomatically = false
        languages.onPickVersion = { [weak self] in self?.load() }
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.25, preferredTimescale: 600), queue: .main
        ) { [weak self] time in
            self?.timeChanged(time.seconds)
        }
        observePlayer()
        observeSystem()
        player.publisher(for: \.isExternalPlaybackActive)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.isOnOtherScreen = $0 }
            .store(in: &subscriptions)
    }

    deinit {
        if let timeObserver { player.removeTimeObserver(timeObserver) }
    }

    private func updateSubtitles() {
        languages.streamSubtitles.isDrawnBySystem = isInSmallWindow || isOnOtherScreen
    }

    /// Plays something new from where the viewer stopped last time.
    func open(_ newSource: PlaybackSource) {
        savePosition()
        let show = newSource.show
        let lastPosition = show.flatMap { MediathekRepository.shared.playbackPosition(for: $0.id) } ?? 0
        source = newSource
        // A few seconds earlier, to get back into the story
        currentTime = max(0, lastPosition - 4)
        savedTime = currentTime
        duration = 0
        liveWindow = nil
        liveDelay = nil
        failedAttempts = 0
        nextEpisode = nil
        replacement = nil
        languages.forgetChoice(unlessFor: show?.id ?? newSource.channel?.id ?? "")
        languages.reset(for: show, isDownloaded: newSource.file != nil)
        quality = AppSettings.shared.preferredQuality(available: availableQualities)
        isPlaying = true
        load()
    }

    func close() {
        savePosition()
        cancelSleepTimer()
        loadTask?.cancel()
        player.pause()
        player.replaceCurrentItem(with: nil)
        languages.reset(for: nil)
        source = nil
        phase = .closed
        resumesWhenConnected = false
        isPlaying = false
        currentTime = 0
        duration = 0
        liveWindow = nil
        asksForMobileData = false
        nextEpisode = nil
        replacement = nil
        allowsMobileDataOnce = false
        updateNowPlayingInfo()
        audioSession.deactivate()
    }

    func play() {
        audioSession.activate()
        if !isLive, duration > 0, currentTime >= duration - 1 { seek(to: 0) }
        isPlaying = true
        player.play()
        updateNowPlayingInfo()
    }

    func pause() {
        isPlaying = false
        player.pause()
        savePosition()
        updateNowPlayingInfo()
    }

    func togglePlayPause() {
        isPlaying ? pause() : play()
    }

    func seek(to time: TimeInterval) {
        currentTime = time
        savePosition()
        languages.timeChanged(time)
        let target = CMTime(seconds: time, preferredTimescale: 600)
        // The player does not accept a completion handler before
        guard player.currentItem?.status == .readyToPlay else { return player.seek(to: target) }
        seekTarget = time
        player.seek(to: target) { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, self.seekTarget == time else { return }
                self.seekTarget = nil
                self.updateNowPlayingInfo()
            }
        }
    }

    private func timeChanged(_ time: TimeInterval) {
        guard phase == .ready, seekTarget == nil, player.timeControlStatus == .playing else { return }
        currentTime = time
        languages.timeChanged(time)
        if isLive { updateLiveWindow() }
        if let show = source?.show { HistoryStore.shared.playing(show, position: time, duration: duration) }
        prepareNextEpisode()
        // Pausing, seeking, closing and going to the background save as well
        if abs(time - savedTime) >= 10 { savePosition() }
    }

    func savePosition() {
        guard let show = source?.show, currentTime > 0 else { return }
        let length = duration > 0 ? duration : TimeInterval(show.duration ?? 0)
        guard length > 0 else { return }
        savedTime = currentTime
        MediathekRepository.shared.savePlaybackPosition(show: show, position: min(currentTime, length), duration: length)
        HistoryStore.shared.save()
    }

    // MARK: Sleep timer

    func startSleepTimer(minutes: Int) {
        pause(at: .now.addingTimeInterval(TimeInterval(minutes * 60)))
        UsageReporter.shared.record(.feature(.sleepTimer))
    }

    func extendSleepTimer(minutes: Int) {
        guard let sleepTimerEnd else { return }
        pause(at: sleepTimerEnd.addingTimeInterval(TimeInterval(minutes * 60)))
    }

    func cancelSleepTimer() {
        sleepTask?.cancel()
        sleepTimerEnd = nil
    }

    private func pause(at end: Date) {
        sleepTask?.cancel()
        sleepTimerEnd = end
        sleepTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(end.timeIntervalSinceNow))
            guard !Task.isCancelled, let self else { return }
            sleepTimerEnd = nil
            pause()
        }
    }
}

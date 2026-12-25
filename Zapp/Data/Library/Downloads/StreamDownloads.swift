import AVFoundation
import CoreMedia

/// Stores videos that broadcasters only offer as stream. Only the system can do that, in its own process,
/// so there is no other way if it does not work for this app.
@MainActor
final class StreamDownloads: NSObject, VideoLoading {
    private struct Running {
        let task: AVAssetDownloadTask
        /// Nil if it was started before the app was closed. Then nobody knows it, and it must not use the mobile network.
        let wifiOnly: Bool?
        let observation: NSKeyValueObservation
        var percent = 0
    }

    static let shared = StreamDownloads()
    static let sessionIdentifier = "com.yonn2222.Zapp.streams"

    var onEvent: (String, VideoLoadingEvent) -> Void = { _, _ in }
    /// Has to be called when the system started the app only to hear about finished downloads.
    var onBackgroundEventsDone: (() -> Void)?
    /// The list of the parts has to be loaded first, that needs the network and the app.
    let goesOnWithoutApp = false
    private var running: [String: Running] = [:]
    private var isBackgroundProven = false
    private var backgroundCheck: Task<Void, Never>?
    private lazy var session = AVAssetDownloadURLSession(
        configuration: .background(withIdentifier: Self.sessionIdentifier),
        assetDownloadDelegate: self,
        delegateQueue: .main
    )

    // MARK: VideoLoading

    func restore(isWanted: (String) -> Bool) async {
        for case let task as AVAssetDownloadTask in await session.allTasks where [.running, .suspended].contains(task.state) {
            if let id = task.taskDescription, isWanted(id), running[id] == nil {
                follow(task, of: id, wifiOnly: nil)
                watchBackground()
            } else if !running.values.contains(where: { $0.task === task }) {
                end(task)
            }
        }
    }

    /// A paused one stays in the list of the system.
    func isRunning(_ showId: String) -> Bool { running[showId]?.task.state == .running }

    func hasPart(of download: PersistedMediathekShow) -> Bool {
        running[download.apiId] != nil || download.hasFile
    }

    /// Streams do not say their size, so this is what a second usually needs.
    func expectedBytes(of download: PersistedMediathekShow) async -> Int64? {
        let bytesPerSecond: Int64 = switch download.qualityToLoad {
        case .low: 100_000
        case .medium: 200_000
        case .high: 350_000
        }
        return download.show.duration.map { Int64($0) * bytesPerSecond }
    }

    func start(_ download: PersistedMediathekShow, wifiOnly: Bool) async throws {
        let id = download.apiId, show = download.show
        if let paused = running[id], paused.task.state == .suspended, (paused.wifiOnly ?? false) == wifiOnly {
            paused.task.resume()
            watchBackground()
            return
        }
        if let old = running.removeValue(forKey: id) { end(old.task) }

        let prefersOriginal = AppSettings.shared.preferredAudio == .original
        let version = prefersOriginal ? show.versions.first(where: \.isOriginal) : nil
        // With the stored part as address the system adds what is missing
        let part = download.hasFile ? download.localVideoURL : nil
        guard let address = part ?? version?.url_hls.flatMap({ URL(string: $0) }) ?? show.adaptiveUrl else { throw URLError(.badURL) }

        let asset = AVURLAsset(url: address, options: [AVURLAssetAllowsCellularAccessKey: !wifiOnly])
        let (isProtected, duration, variants) = try await asset.load(.hasProtectedContent, .duration, .variants)
        // The system raises an exception for live streams
        guard !isProtected, duration.isNumeric else { throw URLError(.noPermissionsToReadFile) }

        let configuration = AVAssetDownloadConfiguration(asset: asset, title: show.title)
        let variant = StreamChoice.variant(of: variants, for: download.qualityToLoad)
        if part == nil, try await StreamProtection.isProtected(address, bitRate: variant?.peakBitRate, client: .live) {
            throw DownloadError.gone
        }
        if let variant {
            configuration.primaryContentConfiguration.variantQualifiers = [AVAssetVariantQualifier(variant: variant)]
        }
        configuration.primaryContentConfiguration.mediaSelections = try await StreamChoice.selections(
            of: asset, prefersOriginal: prefersOriginal
        )

        try Task.checkCancellation()
        let task = session.makeAssetDownloadTask(downloadConfiguration: configuration)
        task.taskDescription = id
        follow(task, of: id, wifiOnly: wifiOnly)
        task.resume()
        watchBackground()
    }

    func stop(_ showId: String) async {
        running[showId]?.task.suspend()
    }

    func cancel(_ showId: String) {
        if let task = running.removeValue(forKey: showId)?.task { end(task) }
    }

    /// Without a description nothing is reported about the task any more.
    private func end(_ task: URLSessionTask) {
        task.taskDescription = nil
        task.cancel()
    }

    // MARK: Reports of the system

    private func follow(_ task: AVAssetDownloadTask, of showId: String, wifiOnly: Bool?) {
        let observation = task.progress.observe(\.fractionCompleted) { [weak self] progress, _ in
            let share = progress.fractionCompleted
            Task { @MainActor [weak self] in self?.progressed(showId, to: share) }
        }
        running[showId] = Running(task: task, wifiOnly: wifiOnly, observation: observation)
    }

    private func progressed(_ showId: String, to share: Double) {
        if share > 0 { isBackgroundProven = true }
        let percent = Int(share * 100)
        guard isRunning(showId), let known = running[showId]?.percent, percent > known else { return }
        running[showId]?.percent = percent
        onEvent(showId, .progress(share))
    }

    /// Without it a download would stay at 0 % for ever where the system does not load anything for this app.
    private func watchBackground() {
        guard backgroundCheck == nil, !isBackgroundProven else { return }
        let isReady = { DownloadConditions.live.isAppActive() && DownloadConditions.live.networkWait == nil }
        backgroundCheck = Task {
            let isStuck = await staysStill(every: .seconds(20), isReady: isReady) {
                !isBackgroundProven && running.values.contains { $0.task.state == .running }
            }
            backgroundCheck = nil
            guard isStuck else { return }
            for (id, download) in running where download.task.state == .running {
                cancel(id)
                onEvent(id, .failed(DownloadError.other))
            }
        }
    }

    /// Nil for a task that was ended, or whose show is already loaded again by a newer one.
    private func showId(of task: URLSessionTask) -> String? {
        guard let id = task.taskDescription else { return nil }
        if let current = running[id]?.task, current !== task { return nil }
        return id
    }

    private func ended(_ task: URLSessionTask, _ error: (any Error)?) {
        guard let id = showId(of: task) else { return }
        running[id] = nil
        onEvent(id, error.map(event) ?? .finished)
    }

    private func event(for error: any Error) -> VideoLoadingEvent {
        if (error as? URLError)?.backgroundTaskCancelledReason != nil { return .interrupted }
        // With the display of the running download on the lock screen
        if (error as? CocoaError)?.code == .userCancelled { return .endedByUser }
        return .failed(error)
    }
}

/// The session calls these on the main queue, see `delegateQueue`.
extension StreamDownloads: nonisolated AVAssetDownloadDelegate {
    nonisolated func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask, willDownloadTo location: URL) {
        MainActor.assumeIsolated {
            if let id = showId(of: assetDownloadTask) {
                onEvent(id, .location(location))
            } else {
                try? FileManager.default.removeItem(at: location)
            }
        }
    }

    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        MainActor.assumeIsolated { ended(task, error) }
    }

    nonisolated func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        MainActor.assumeIsolated {
            onBackgroundEventsDone?()
            onBackgroundEventsDone = nil
        }
    }
}

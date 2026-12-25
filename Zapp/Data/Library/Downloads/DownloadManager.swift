import Combine
import Foundation
import OSLog
import UIKit

/// Decides what happens with every download. The state is only kept in `DownloadStore`, which is what all views show.
@MainActor
final class DownloadManager {
    enum Address {
        /// Saved with the download, so it can be too old.
        case stored
        /// Has just come from the broadcaster.
        case new
        case askSource
    }

    /// A download the loader works on.
    struct Run {
        let address: Address
        let wifiOnly: Bool
        /// Whether it went on with something loaded before.
        var hadPart = false
        var preparation: Task<Void, Never>?
    }

    static let shared = DownloadManager(
        store: .shared, files: FileDownloads.shared, streams: StreamDownloads.shared, conditions: .live
    )

    let store: DownloadStore
    let conditions: DownloadConditions
    let logger = Logger(subsystem: "com.yonn2222.Zapp", category: "DownloadManager")
    /// Gives the show with its current addresses.
    var loadShow: (MediathekShow) async throws -> MediathekShow = { $0 }
    var runs: [String: Run] = [:]
    /// How often a download was tried again without loading anything.
    var attempts: [String: Int] = [:]
    /// Before that nobody knows what the system still loads, so nothing may be started a second time.
    private(set) var isRestored = false

    private let files: any VideoLoading
    private let streams: any VideoLoading
    private var stops: [String: Task<Void, Never>] = [:]
    private var hasAskedLoaders = false
    private var subscriptions = Set<AnyCancellable>()

    init(store: DownloadStore, files: any VideoLoading, streams: any VideoLoading, conditions: DownloadConditions) {
        self.store = store
        self.files = files
        self.streams = streams
        self.conditions = conditions
        for loader in [files, streams] {
            loader.onEvent = { [weak self] showId, event in self?.handle(event, of: showId) }
        }
    }

    // MARK: Start of the app

    func startUp() {
        // Also those that an older version of the app has stored
        for file in store.downloads.compactMap(\.localVideoURL) + [DownloadThumbnailStore.directory] {
            try? file.excludeFromBackup()
        }
        NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)
            .sink { [weak self] _ in
                self?.checkFiles()
                self?.conditionsChanged()
            }
            .store(in: &subscriptions)
        NetworkMonitor.shared.$connectionType
            .dropFirst()
            .removeDuplicates()
            // The value is set after it was published
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.conditionsChanged() }
            .store(in: &subscriptions)
        Task { await restore() }
        Task(priority: .utility) { await loadMissingPictures() }
    }

    /// Finds out what the system has done while the app was closed, and goes on with everything else.
    func restore() async {
        checkFiles()
        let isFinished = { (download: PersistedMediathekShow) in [.completed, .fileMissing].contains(download.downloadStatus) }
        let unfinished = BuildConfiguration.downloadsEnabled ? store.downloads.filter { !isFinished($0) } : []
        let known = Set(unfinished.map(\.apiId))
        // The user can delete one before the system has answered
        let isWanted = { [store] id in known.contains(id) && store.download(id) != nil }
        Task {
            await files.restore(isWanted: isWanted)
            await streams.restore(isWanted: isWanted)
            hasAskedLoaders = true
        }
        // A system that does not answer must not hold up the downloads
        for _ in 0..<30 where !hasAskedLoaders { try? await Task.sleep(for: .milliseconds(100)) }
        // It reports what has ended meanwhile right after this answer
        try? await Task.sleep(for: .milliseconds(300))

        for download in store.downloads where !isFinished(download) {
            let apiId = download.apiId
            if !BuildConfiguration.downloadsEnabled {
                deleteDownload(apiId: apiId)
            } else if loader(of: download).isRunning(apiId), runs[apiId] == nil {
                if download.downloadStatus.isUnfinished {
                    runs[apiId] = Run(address: .stored, wifiOnly: conditions.wifiOnly())
                } else {
                    await loader(of: download).stop(apiId)
                }
            }
        }
        isRestored = true
        conditionsChanged()
    }

    /// The user or the system can delete a file at any time.
    func checkFiles() {
        for download in store.downloads {
            if download.downloadStatus == .completed && !download.isPlayable { setStatus(.fileMissing, of: download.apiId) }
            if download.downloadStatus == .fileMissing && download.isFileComplete { setStatus(.completed, of: download.apiId) }
        }
    }

    /// The network, the free space or "only on Wi-Fi" may be different now. Goes on with everything that waits.
    func conditionsChanged() {
        guard isRestored else { return }
        for download in store.downloads where download.downloadStatus.isUnfinished {
            let apiId = download.apiId
            guard let run = runs[apiId] else {
                begin(apiId)
                continue
            }
            if run.wifiOnly != conditions.wifiOnly() {
                halt(download)
                begin(apiId)
            } else if let wait = conditions.networkWait {
                setStatus(wait, of: apiId)
            } else if download.downloadStatus != .downloading {
                setStatus(.queued, of: apiId)
            }
        }
    }

    // MARK: What the user does

    /// Replaces an older download of the show. The addresses have just been loaded.
    func startDownload(show: MediathekShow, quality: MediathekShow.Quality) {
        guard BuildConfiguration.downloadsEnabled else { return }

        endLoading(of: show.id)
        // An older download keeps its place in the list and its owners
        var downloads = store.downloads
        let index = downloads.firstIndex { $0.apiId == show.id }
        var download = PersistedMediathekShow(show: show)
        if let index {
            removeFiles(of: downloads[index])
            download.owners = downloads[index].owners
            download.offerIds = downloads[index].offerIds
        }
        download.downloadStatus = .queued
        download.downloadQuality = quality
        if let index { downloads[index] = download } else { downloads.append(download) }
        store.saveDownloads(downloads)
        begin(show.id, address: .new)
    }

    func pause(_ apiId: String) {
        guard let download = store.download(apiId), download.downloadStatus.isUnfinished else { return }
        halt(download)
        setStatus(.paused, of: apiId)
    }

    /// Goes on with a paused or failed download, or loads a missing file again.
    func resume(_ apiId: String) {
        guard BuildConfiguration.downloadsEnabled, let download = store.download(apiId),
              [.paused, .failed, .fileMissing].contains(download.downloadStatus) else { return }
        if download.downloadStatus == .fileMissing { forgetVideo(of: apiId) }
        attempts[apiId] = nil
        store.update(apiId) { download in
            download.downloadStatus = .queued
            download.downloadError = nil
        }
        begin(apiId, address: .askSource)
    }

    /// Also ends a download that is still running.
    func deleteDownload(apiId: String) {
        endLoading(of: apiId)
        var downloads = store.downloads
        guard let index = downloads.firstIndex(where: { $0.apiId == apiId }) else { return }
        removeFiles(of: downloads.remove(at: index))
        store.saveDownloads(downloads)
        // Another one may have waited for the space
        conditionsChanged()
    }

    // MARK: Loading

    /// Does nothing if it is already running or if the user does not want it any more.
    func begin(_ apiId: String, address: Address = .stored) {
        guard let download = store.download(apiId), download.downloadStatus.isUnfinished, runs[apiId] == nil else { return }
        let wait = conditions.networkWait
        setStatus(wait ?? .queued, of: apiId)
        if wait != nil && !loader(of: download).goesOnWithoutApp { return }

        var run = Run(address: address, wifiOnly: conditions.wifiOnly())
        run.preparation = Task { await prepare(apiId) }
        runs[apiId] = run
    }

    private func prepare(_ apiId: String) async {
        await stops[apiId]?.value
        do {
            try Task.checkCancellation()
            if needsAddress(apiId) { try await loadAddress(of: apiId) }
            guard let download = store.download(apiId) else { return }
            if download.expectedDownloadBytes == nil, let bytes = await loader(of: download).expectedBytes(of: download) {
                try Task.checkCancellation()
                store.update(apiId) { $0.expectedDownloadBytes = bytes }
            }
            try Task.checkCancellation()
            try await startLoader(apiId)
            await savePicture(of: apiId)
        } catch {
            // Whoever cancelled has already changed the entry
            if !Task.isCancelled { failed(apiId, error) }
        }
    }

    private func startLoader(_ apiId: String) async throws {
        guard let download = store.download(apiId), let run = runs[apiId] else { return }
        if lacksSpace(for: download) {
            runs[apiId] = nil
            setStatus(.waitingForSpace, of: apiId)
            return
        }
        let loader = loader(of: download)
        runs[apiId]?.hadPart = loader.hasPart(of: download)
        if !loader.hasPart(of: download) { forgetProgress(of: apiId) }
        try await loader.start(download, wifiOnly: run.wifiOnly)
        if store.download(apiId)?.downloadStatus == .queued { setStatus(.downloading, of: apiId) }
    }

    /// The others that are loading need their space too.
    func lacksSpace(for download: PersistedMediathekShow) -> Bool {
        let others = store.downloads.filter { $0.apiId != download.apiId && loader(of: $0).isRunning($0.apiId) }
        return conditions.lacksSpace(for: download.missingBytes + others.map(\.missingBytes).reduce(0, +))
    }

    private func needsAddress(_ apiId: String) -> Bool {
        guard let download = store.download(apiId), let address = runs[apiId]?.address else { return false }
        // The stored part of a stream knows where the rest is, otherwise its address expires soon
        if download.show.storesStream { return address != .new && !streams.hasPart(of: download) }
        return address == .askSource
    }

    /// Without an answer the known address is tried. A new address belongs to another file, so nothing of the old one fits.
    private func loadAddress(of apiId: String) async throws {
        guard let old = store.download(apiId) else { return }
        let show: MediathekShow
        do {
            show = try await loadShow(old.show)
        } catch where DownloadError(error) != .gone {
            return
        }
        try Task.checkCancellation()

        let qualities = show.downloadQualities
        guard !qualities.isEmpty else { throw DownloadError.gone }
        let known = old.downloadQuality.flatMap { qualities.contains($0) ? $0 : nil }
        let quality = known ?? AppSettings.shared.preferredQuality(available: qualities)
        if old.show.downloadAddress(for: old.qualityToLoad) != show.downloadAddress(for: quality) { forgetVideo(of: apiId) }
        store.update(apiId) { download in
            download.show = show
            download.downloadQuality = quality
        }
    }

    /// Ends the loading for now and keeps what has arrived.
    private func halt(_ download: PersistedMediathekShow) {
        let apiId = download.apiId, loader = loader(of: download), earlier = stops[apiId]
        runs.removeValue(forKey: apiId)?.preparation?.cancel()
        attempts[apiId] = nil
        stops[apiId] = Task {
            await earlier?.value
            await loader.stop(apiId)
            if let download = store.download(apiId), download.downloadStatus == .paused, !loader.hasPart(of: download) { forgetProgress(of: apiId) }
        }
    }

    private func endLoading(of apiId: String) {
        runs.removeValue(forKey: apiId)?.preparation?.cancel()
        attempts[apiId] = nil
        files.cancel(apiId)
        streams.cancel(apiId)
    }

    private func loader(of download: PersistedMediathekShow) -> any VideoLoading {
        download.show.storesStream ? streams : files
    }

    // MARK: State and files

    func setStatus(_ status: DownloadStatus, of apiId: String) {
        guard let download = store.download(apiId), download.downloadStatus != status else { return }
        store.update(apiId) { $0.downloadStatus = status }
    }

    /// Everything that was loaded of the video, but not its picture.
    func forgetVideo(of apiId: String) {
        files.cancel(apiId)
        streams.cancel(apiId)
        if let path = store.download(apiId)?.localVideoURL?.path { removeIfExists(path) }
        store.update(apiId) { download in
            download.downloadedVideoPath = nil
            download.expectedDownloadBytes = nil
        }
        forgetProgress(of: apiId)
    }

    private func forgetProgress(of apiId: String) {
        store.update(apiId) { download in
            download.downloadProgress = 0
            download.downloadedBytes = 0
        }
    }

    private func removeFiles(of download: PersistedMediathekShow) {
        [download.localVideoURL?.path, download.localThumbnailURL?.path].compactMap { $0 }.forEach(removeIfExists)
    }

    func removeIfExists(_ path: String) {
        guard FileManager.default.fileExists(atPath: path) else { return }
        do {
            try FileManager.default.removeItem(atPath: path)
        } catch {
            logger.error("Could not remove \(path): \(String(describing: error))")
        }
    }
}

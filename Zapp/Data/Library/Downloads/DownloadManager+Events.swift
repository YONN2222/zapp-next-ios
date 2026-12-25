import Foundation
import OSLog

/// What happens while a download runs, and what follows when it ends.
extension DownloadManager {
    func handle(_ event: VideoLoadingEvent, of apiId: String) {
        switch event {
        case .location(let url):
            saveLocation(url, of: apiId)
        case .loaded(let bytes, let expectedBytes):
            let expected = expectedBytes ?? store.download(apiId)?.expectedDownloadBytes
            saveProgress(of: apiId, share: expected.map { Double(bytes) / Double(max(1, $0)) }) { download in
                download.downloadedBytes = bytes
                download.expectedDownloadBytes = expected
            }
        case .progress(let share):
            saveProgress(of: apiId, share: share) { _ in }
        case .finished:
            finish(apiId)
        case .failed(let error):
            failed(apiId, error)
        case .interrupted:
            runs[apiId] = nil
            // The system also ends paused ones
            guard store.download(apiId)?.downloadStatus.isUnfinished == true else { return }
            setStatus(.queued, of: apiId)
            // Otherwise it goes on when the app is opened again
            if isRestored, conditions.isAppActive() { begin(apiId) }
        case .endedByUser:
            runs[apiId] = nil
            setStatus(.paused, of: apiId)
        }
    }

    /// Right away, so the files are found and deleted even if the app ends now.
    private func saveLocation(_ url: URL, of apiId: String) {
        let old = store.download(apiId)?.localVideoURL
        let isWanted = store.update(apiId) { $0.downloadedVideoPath = url.path }
        if !isWanted {
            removeIfExists(url.path)
        } else if let old, old.lastPathComponent != url.lastPathComponent {
            removeIfExists(old.path)
        }
    }

    private func saveProgress(of apiId: String, share: Double?, change: (inout PersistedMediathekShow) -> Void) {
        guard store.download(apiId)?.downloadStatus.isUnfinished == true else { return }
        attempts[apiId] = nil
        store.update(apiId) { download in
            download.downloadStatus = .downloading
            if let share { download.downloadProgress = Int(min(1, share) * 100) }
            change(&download)
        }
    }

    // MARK: The end

    private func finish(_ apiId: String) {
        runs[apiId] = nil
        attempts[apiId] = nil
        guard let download = store.download(apiId) else { return }
        guard let videoURL = download.localVideoURL, download.hasFile else {
            failed(apiId, CocoaError(.fileNoSuchFile))
            return
        }
        // At once, the system may end the app right after this event
        store.update(apiId) { download in
            download.downloadStatus = .completed
            download.downloadProgress = 100
        }
        Task {
            let bytes = try? await awayFromMainActor { videoURL.bytesOnDisk }
            if let bytes, store.download(apiId)?.downloadStatus == .completed {
                store.update(apiId) { download in
                    download.downloadedBytes = bytes
                    download.expectedDownloadBytes = bytes
                }
            }
            // Can take long, and the video can be watched without it
            await savePicture(of: apiId)
        }
    }

    /// Waits, tries again, starts over or gives up. The loaded part stays unless it is useless.
    func failed(_ apiId: String, _ error: any Error) {
        logger.error("Download failed: \(String(describing: error))")
        let run = runs.removeValue(forKey: apiId)
        guard let download = store.download(apiId), download.downloadStatus.isUnfinished else { return }
        let reason = DownloadError(error)

        if DownloadError.isFullDisk(error) || lacksSpace(for: download) {
            setStatus(.waitingForSpace, of: apiId)
        } else if reason == .connection, let wait = conditions.networkWait {
            setStatus(wait, of: apiId)
        } else if reason != .connection, let run, run.hadPart || run.address == .stored {
            // The part may be broken or the address too old
            forgetVideo(of: apiId)
            begin(apiId, address: .askSource)
        } else if reason == .connection || reason == .other,
                  let delay = conditions.delay(beforeRetry: attempts[apiId, default: 0], after: error) {
            attempts[apiId, default: 0] += 1
            setStatus(.queued, of: apiId)
            retry(apiId, after: delay)
        } else {
            attempts[apiId] = nil
            store.update(apiId) { download in
                download.downloadStatus = .failed
                download.downloadError = reason
            }
        }
    }

    private func retry(_ apiId: String, after delay: Duration) {
        let time = BackgroundTime()
        time.begin()
        Task {
            try? await Task.sleep(for: delay)
            // Does nothing if the user has paused or deleted it meanwhile
            begin(apiId)
            time.end()
        }
    }

    // MARK: Pictures

    /// Pictures that could not be saved with the download. Called once at launch.
    func loadMissingPictures() async {
        for download in store.downloads { await savePicture(of: download.apiId) }
    }

    /// A video without an image gets a frame of itself, so it has to be complete.
    func savePicture(of apiId: String) async {
        guard let download = store.download(apiId), download.downloadedThumbnailPath == nil,
              download.show.imageUrl != nil || download.isPlayable,
              let path = await DownloadThumbnailStore.saveThumbnail(of: download.show, videoURL: download.localVideoURL) else { return }
        let isSaved = store.update(apiId) { $0.downloadedThumbnailPath = path }
        if !isSaved { removeIfExists(path) }
    }
}

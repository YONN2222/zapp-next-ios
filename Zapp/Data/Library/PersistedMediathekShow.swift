import Foundation

struct PersistedMediathekShow: Identifiable, Codable {
    let id: Int
    let apiId: String
    var show: MediathekShow
    var downloadStatus: DownloadStatus = .none
    /// Only while the status says that it failed.
    var downloadError: DownloadError?
    /// Nil for downloads of older versions of the app.
    var downloadQuality: MediathekShow.Quality?
    var downloadProgress: Int = 0
    var downloadedVideoPath: String?
    var downloadedThumbnailPath: String?
    var downloadedBytes: Int64 = 0
    var expectedDownloadBytes: Int64?
    /// Profiles that downloaded it, only for downloads.
    var owners: Set<String>?
    /// The same video at every broadcaster that offers it, as far as its pages were opened. Only for downloads.
    var offerIds: Set<String>?
    var playbackPosition: TimeInterval = 0
    var videoDuration: TimeInterval = 0
    var lastPlayedBackAt: Date?
    var createdAt: Date
    var updatedAt: Date
}

/// Every state a download can be in. A download has exactly one of them, all views read it from here.
enum DownloadStatus: String, Codable {
    case none = "NONE"
    /// Starts in a moment.
    case queued = "QUEUED"
    case waitingForWifi = "WAITING_WIFI"
    case waitingForInternet = "WAITING_INTERNET"
    case waitingForSpace = "WAITING_SPACE"
    case downloading = "DOWNLOADING"
    case paused = "PAUSED"
    case completed = "COMPLETED"
    case failed = "FAILED"
    /// Was completed, but the file is gone or damaged.
    case fileMissing = "FILE_MISSING"

    /// Goes on by itself, now or later.
    var isUnfinished: Bool {
        switch self {
        case .queued, .waitingForWifi, .waitingForInternet, .waitingForSpace, .downloading: true
        case .none, .paused, .completed, .failed, .fileMissing: false
        }
    }
}

extension PersistedMediathekShow {
    init(show: MediathekShow) {
        self.init(id: Int.random(in: 1...Int.max), apiId: show.id, show: show, createdAt: Date(), updatedAt: Date())
    }

    /// Watched share from 0 to 1, 0 if the length is unknown.
    var progress: Double {
        videoDuration > 0 ? playbackPosition / videoDuration : 0
    }

    /// The last minutes are usually credits.
    var isFinished: Bool {
        progress >= 0.95
    }

    var remainingMinutes: Int {
        max(1, Int((videoDuration - playbackPosition) / 60))
    }

    // The system moves the folders of the app with every update, so only the end of the saved path counts.
    var localVideoURL: URL? {
        guard let downloadedVideoPath else { return nil }
        // The system chooses the place of a stored stream
        if downloadedVideoPath.hasSuffix(".movpkg"), let library = downloadedVideoPath.range(of: "/Library/", options: .backwards) {
            return URL.homeDirectory.appending(path: "Library/" + downloadedVideoPath[library.upperBound...])
        }
        return URL.documentsDirectory.appending(path: (downloadedVideoPath as NSString).lastPathComponent)
    }

    var localThumbnailURL: URL? {
        guard let downloadedThumbnailPath else { return nil }
        return DownloadThumbnailStore.directory.appending(path: (downloadedThumbnailPath as NSString).lastPathComponent)
    }

    // MARK: Downloads

    var qualityToLoad: MediathekShow.Quality { downloadQuality ?? .high }

    /// 0 if the size is unknown.
    var missingBytes: Int64 {
        (expectedDownloadBytes ?? 0) / 100 * Int64(100 - downloadProgress)
    }

    /// Of a stream it can also be a part.
    var hasFile: Bool {
        localVideoURL.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
    }

    /// The system only removes stored streams as a whole.
    var isFileComplete: Bool {
        guard let localVideoURL, hasFile else { return false }
        return localVideoURL.pathExtension == "movpkg" || localVideoURL.bytesOnDisk >= downloadedBytes
    }

    var isPlayable: Bool { downloadStatus == .completed && isFileComplete }

    /// Whether it is one of these videos, maybe loaded from another broadcaster.
    func isSameVideo(asOneOf ids: [String]) -> Bool {
        ids.contains(apiId) || offerIds?.isDisjoint(with: ids) == false
    }
}

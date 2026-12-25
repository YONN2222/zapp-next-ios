import Foundation
import Testing
@testable import Zapp

@MainActor
@Suite(.enabled(if: BuildConfiguration.downloadsEnabled))
struct StreamDownloadTests {
    private let store = DownloadStore(defaults: UserDefaults(suiteName: UUID().uuidString)!)
    private let streams = FakeLoader()
    private let manager: DownloadManager
    private let show: MediathekShow = {
        var show = TestShow.make(id: "arte:1", address: "")
        show.url_hls = "https://example.org/master.m3u8"
        return show
    }()

    init() {
        manager = DownloadManager(store: store, files: FakeLoader(), streams: streams, conditions: FakeDevice().conditions)
    }

    private var download: PersistedMediathekShow? { store.downloads.first }

    /// Like the system does it: a folder with parts somewhere in the library.
    private func makeStoredStream() throws -> URL {
        let folder = URL.libraryDirectory.appending(path: "Caches/\(UUID().uuidString).movpkg")
        try FileManager.default.createDirectory(at: folder.appending(path: "video"), withIntermediateDirectories: true)
        try Data(count: 700).write(to: folder.appending(path: "video/1.frag"))
        try Data(count: 300).write(to: folder.appending(path: "boot.xml"))
        return folder
    }

    @Test func streamIsStoredWithProgressAndSizeAndDeletedAgain() async throws {
        let folder = try makeStoredStream()

        manager.startDownload(show: show, quality: .medium)
        try await wait { streams.isRunning("arte:1") }
        streams.onEvent("arte:1", .location(folder))
        streams.onEvent("arte:1", .progress(0.42))
        #expect(download?.downloadStatus == .downloading)
        #expect(download?.downloadProgress == 42)

        streams.onEvent("arte:1", .finished)
        // The app can be ended right after it
        #expect(download?.downloadStatus == .completed)
        try await wait { download?.downloadedBytes == 1000 }
        #expect(download?.localVideoURL?.standardizedFileURL == folder.standardizedFileURL)

        manager.deleteDownload(apiId: "arte:1")
        #expect(store.downloads.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }

    @Test func deletedDownloadLeavesNoFilesBehind() async throws {
        let folder = try makeStoredStream()
        manager.startDownload(show: show, quality: .high)
        try await wait { streams.isRunning("arte:1") }

        manager.deleteDownload(apiId: "arte:1")
        #expect(streams.cancelled.last == "arte:1")
        // The system can still tell where it was going to store it
        streams.onEvent("arte:1", .location(folder))

        #expect(store.downloads.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }

    @Test func failedStreamCanBeLoadedAgain() async throws {
        streams.error = URLError(.notConnectedToInternet)
        manager.startDownload(show: show, quality: .low)
        try await wait { download?.downloadStatus == .failed }

        streams.error = nil
        manager.startDownload(show: show, quality: .low)
        try await wait { download?.downloadStatus == .downloading }

        #expect(store.downloads.count == 1)
    }

    /// Addresses of streams expire, those of the stored part are inside of it.
    @Test func addressIsAskedForUnlessAPartIsStored() async throws {
        var asked = 0
        manager.loadShow = { show in
            asked += 1
            return show
        }
        var waiting = PersistedMediathekShow(show: show)
        waiting.downloadStatus = .waitingForInternet
        store.saveDownloads([waiting])
        await manager.restore()
        try await wait { streams.isRunning("arte:1") }
        #expect(asked == 1)

        manager.pause("arte:1")
        manager.resume("arte:1")
        try await wait { streams.starts.count == 2 }
        #expect(streams.starts.last?.hadPart == true)
        #expect(asked == 1)
    }

    @Test func storedStreamIsFoundAfterAnAppUpdate() {
        var download = PersistedMediathekShow(show: show)
        download.downloadedVideoPath = "/private/var/mobile/Containers/Data/Application/OLD/Library/com.apple.UserManagedAssets.x1/Film_1.movpkg"

        #expect(download.localVideoURL == URL.homeDirectory.appending(path: "Library/com.apple.UserManagedAssets.x1/Film_1.movpkg"))
    }

    @Test func fileComesFirst() {
        var withFile = show
        withFile.url_video = "https://example.org/video.mp4"

        #expect(show.downloadQualities == [.low, .medium, .high])
        #expect(show.storesStream)
        #expect(!withFile.storesStream)
        #expect(TestShow.make(id: "1", address: "").downloadQualities.isEmpty)
    }

    /// Sizes of a stream of ARTE, H.265 comes second.
    @Test(arguments: [(MediathekShow.Quality.low, 0), (.medium, 3), (.high, 1)])
    func nextSmallerVariantIsStored(quality: MediathekShow.Quality, index: Int) {
        let sizes = [
            StreamChoice.Size(height: 432, bitRate: 600),
            StreamChoice.Size(height: 1080, bitRate: 1800),
            StreamChoice.Size(height: 720, isH265: true, bitRate: 1500),
            StreamChoice.Size(height: 720, bitRate: 1000)
        ]

        #expect(StreamChoice.index(of: sizes, for: quality) == index)
        #expect(StreamChoice.index(of: [], for: quality) == nil)
    }
}

import Foundation
import Testing
@testable import Zapp

@MainActor
struct DownloadTests {
    /// An app update moves the documents folder, so the saved paths point to a folder that is gone.
    @Test func filesAreFoundAfterAnAppUpdate() {
        var download = PersistedMediathekShow(id: 1, apiId: "1", show: TestShow.make(id: "1"), createdAt: .now, updatedAt: .now)
        download.downloadedVideoPath = "/var/mobile/Containers/Data/Application/OLD/Documents/film.mp4"
        download.downloadedThumbnailPath = "/var/mobile/Containers/Data/Application/OLD/Documents/Thumbnails/film.jpg"

        #expect(download.localVideoURL == URL.documentsDirectory.appending(path: "film.mp4"))
        #expect(download.localThumbnailURL == URL.documentsDirectory.appending(path: "Thumbnails/film.jpg"))
    }

    @Test func storedVideosAreNotPartOfTheBackup() throws {
        let file = URL.documentsDirectory.appending(path: "\(UUID().uuidString).mp4")
        try Data([1]).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let store = DownloadStore(defaults: UserDefaults(suiteName: UUID().uuidString)!)
        var download = PersistedMediathekShow(show: TestShow.make(id: "1"))
        download.downloadStatus = .completed
        download.downloadedVideoPath = file.path
        store.saveDownloads([download])

        DownloadManager(store: store, files: FakeLoader(), streams: FakeLoader(), conditions: FakeDevice().conditions).startUp()

        // A new address, the old one remembers its values
        let values = try URL(filePath: file.path).resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(values.isExcludedFromBackup == true)
    }

    /// Written by the first version, which knew neither the quality nor most of the states.
    @Test func downloadsOfOlderVersionsStay() throws {
        let show = String(decoding: try JSONEncoder().encode(TestShow.make(id: "1")), as: UTF8.self)
        let old = """
        [{"id": 1, "apiId": "1", "show": \(show), "downloadStatus": "DOWNLOADING", "downloadProgress": 30,
          "downloadedBytes": 5, "owners": ["first"], "playbackPosition": 0, "videoDuration": 0, "createdAt": 0, "updatedAt": 0}]
        """
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        defaults.set(Data(old.utf8), forKey: "downloads")

        let download = try #require(DownloadStore(defaults: defaults).download("1"))
        #expect(download.downloadStatus == .downloading)
        #expect(download.owners == ["first"])
        #expect(download.downloadQuality == nil)
    }

    @Test(.enabled(if: !BuildConfiguration.downloadsEnabled))
    func buildWithoutDownloadsOnlyKeepsCompletedOnes() async {
        let store = DownloadStore(defaults: UserDefaults(suiteName: UUID().uuidString)!)
        store.saveDownloads([DownloadStatus.queued, .paused, .failed, .fileMissing].map { status in
            var download = PersistedMediathekShow(show: TestShow.make(id: status.rawValue))
            download.downloadStatus = status
            return download
        })
        let loader = FakeLoader()
        loader.running = ["QUEUED"]

        await DownloadManager(store: store, files: loader, streams: FakeLoader(), conditions: FakeDevice().conditions).restore()

        #expect(store.downloads.map(\.downloadStatus) == [.fileMissing])
        #expect(loader.running.isEmpty)
    }
}

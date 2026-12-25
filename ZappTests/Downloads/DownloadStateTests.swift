import Foundation
import Testing
@testable import Zapp

/// Every state of a download and every way it can end.
@MainActor
@Suite(.enabled(if: BuildConfiguration.downloadsEnabled))
struct DownloadStateTests {
    private let store = DownloadStore(defaults: UserDefaults(suiteName: UUID().uuidString)!)
    private let loader = FakeLoader()
    private let device = FakeDevice()
    private let manager: DownloadManager
    private let id = UUID().uuidString

    init() {
        manager = DownloadManager(store: store, files: loader, streams: FakeLoader(), conditions: device.conditions)
    }

    private var status: DownloadStatus? { store.download(id)?.downloadStatus }

    private func show(_ id: String, address: String = "https://example.org/video.mp4") -> MediathekShow {
        TestShow.make(id: id, address: address)
    }

    /// A download that has loaded 42 %.
    private func startAndLoad() async throws {
        manager.startDownload(show: show(id), quality: .medium)
        try await wait { loader.running == [id] }
        loader.onEvent(id, .loaded(bytes: 420, of: 1000))
    }

    private func makeFile(bytes: Int) throws -> URL {
        let file = URL.documentsDirectory.appending(path: "\(UUID().uuidString).mp4")
        try Data(count: bytes).write(to: file)
        return file
    }

    private func save(_ status: DownloadStatus, id: String) {
        var download = PersistedMediathekShow(show: show(id))
        download.downloadStatus = status
        download.downloadQuality = .medium
        store.saveDownloads(store.downloads + [download])
    }

    // MARK: Running and done

    @Test func downloadRunsAndIsCompletedWithItsFile() async throws {
        try await startAndLoad()
        #expect(status == .downloading)
        #expect(store.download(id)?.downloadProgress == 42)

        let file = try makeFile(bytes: 1000)
        loader.finish(id, at: file)

        #expect(status == .completed)
        #expect(store.download(id)?.isPlayable == true)
        try await wait { store.download(id)?.downloadedBytes == 1000 }
        manager.deleteDownload(apiId: id)
        #expect(!FileManager.default.fileExists(atPath: file.path))
        #expect(store.downloads.isEmpty)
    }

    @Test func twoDownloadsDoNotDisturbEachOther() async throws {
        let other = UUID().uuidString
        try await startAndLoad()
        manager.startDownload(show: show(other), quality: .medium)
        try await wait { loader.running == [id, other] }

        manager.pause(other)
        let file = try makeFile(bytes: 10)
        loader.finish(id, at: file)

        #expect(status == .completed)
        #expect(store.download(other)?.downloadStatus == .paused)
        manager.deleteDownload(apiId: id)
        #expect(store.downloads.map(\.apiId) == [other])
    }

    @Test func downloadDeletedDuringItsFirstRequestStaysDeleted() async throws {
        loader.isHeld = true
        manager.startDownload(show: show(id), quality: .medium)
        try await Task.sleep(for: .milliseconds(50))
        manager.deleteDownload(apiId: id)
        loader.isHeld = false
        try await Task.sleep(for: .milliseconds(100))

        #expect(store.downloads.isEmpty)
        #expect(loader.starts.isEmpty)
    }

    // MARK: Waiting

    @Test(arguments: [
        (NetworkMonitor.ConnectionType.none, false, DownloadStatus.waitingForInternet),
        (.none, true, .waitingForWifi),
        (.cellular, true, .waitingForWifi)
    ])
    func waitsForTheNetworkAndSaysWhy(connection: NetworkMonitor.ConnectionType, wifiOnly: Bool, reason: DownloadStatus) async throws {
        await manager.restore()
        device.connection = connection
        device.wifiOnly = wifiOnly
        manager.startDownload(show: show(id), quality: .medium)
        #expect(status == reason)
        #expect(loader.starts.isEmpty)

        device.connection = .wifi
        manager.conditionsChanged()
        try await wait { status == .downloading }
    }

    /// The system then starts it when there is a network, also if the app is closed by then.
    @Test func systemGetsTheDownloadAlsoWithoutNetwork() async throws {
        loader.goesOnWithoutApp = true
        device.connection = .cellular
        device.wifiOnly = true
        manager.startDownload(show: show(id), quality: .medium)
        try await wait { loader.starts.map(\.wifiOnly) == [true] }

        #expect(status == .waitingForWifi)
        loader.onEvent(id, .loaded(bytes: 1, of: 1000))
        #expect(status == .downloading)
    }

    @Test func lostNetworkIsShownAndTheDownloadGoesOnWhereItStopped() async throws {
        await manager.restore()
        try await startAndLoad()

        device.connection = .none
        manager.conditionsChanged()
        #expect(status == .waitingForInternet)
        loader.fail(id, URLError(.networkConnectionLost))
        #expect(status == .waitingForInternet)
        #expect(store.download(id)?.downloadProgress == 42)

        device.connection = .wifi
        manager.conditionsChanged()
        try await wait { status == .downloading }
        #expect(loader.starts.last?.hadPart == true)
        #expect(store.download(id)?.downloadProgress == 42)
    }

    @Test func spaceIsCheckedBeforeTheStart() async throws {
        let old = UUID().uuidString
        save(.completed, id: old)
        await manager.restore()
        loader.bytes = 5_000_000_000
        device.freeBytes = 5_000_000_000
        manager.startDownload(show: show(id), quality: .medium)
        try await wait { status == .waitingForSpace }
        #expect(loader.starts.isEmpty)

        device.freeBytes = 6_000_000_000
        manager.deleteDownload(apiId: old)
        try await wait { status == .downloading }
    }

    @Test func downloadsShareTheFreeSpace() async throws {
        loader.bytes = 5_000_000_000
        device.freeBytes = 8_000_000_000
        manager.startDownload(show: show(id), quality: .medium)
        try await wait { status == .downloading }
        let second = UUID().uuidString
        manager.startDownload(show: show(second), quality: .medium)

        try await wait { store.download(second)?.downloadStatus == .waitingForSpace }
        #expect(loader.starts.map(\.id) == [id])
    }

    /// The system can have made room for itself by the time the app looks.
    @Test func fullDiskNeverThrowsThePartAway() async throws {
        save(.queued, id: id)
        loader.parts = [id]
        await manager.restore()
        try await wait { loader.running == [id] }
        loader.fail(id, POSIXError(.ENOSPC))

        #expect(status == .waitingForSpace)
        #expect(loader.parts == [id])
    }

    @Test func lostNetworkInsideOfAStreamErrorIsNoBrokenPart() {
        let error = NSError(domain: "AVFoundationErrorDomain", code: -11800, userInfo: [NSUnderlyingErrorKey: URLError(.timedOut)])
        #expect(DownloadError(error) == .connection)
    }

    @Test func fullDeviceWhileLoadingKeepsThePart() async throws {
        try await startAndLoad()
        device.freeBytes = 0
        loader.fail(id, CocoaError(.fileWriteOutOfSpace))

        #expect(status == .waitingForSpace)
        #expect(loader.parts == [id])
    }

    @Test func onlyOnWifiAlsoCountsForRunningDownloads() async throws {
        await manager.restore()
        device.connection = .cellular
        try await startAndLoad()

        device.wifiOnly = true
        manager.conditionsChanged()
        #expect(status == .waitingForWifi)
        try await wait { loader.running.isEmpty }

        device.connection = .wifi
        manager.conditionsChanged()
        try await wait { loader.starts.last == FakeLoader.Start(id: id, address: "https://example.org/video.mp4", wifiOnly: true, hadPart: true) }
    }

    // MARK: Paused

    @Test func pausedDownloadGoesOnWithItsPart() async throws {
        await manager.restore()
        try await startAndLoad()
        manager.pause(id)
        #expect(status == .paused)
        manager.conditionsChanged()
        #expect(status == .paused)

        manager.loadShow = { show in TestShow.make(id: show.id, address: "https://example.org/video.mp4?key=new") }
        manager.resume(id)
        try await wait { status == .downloading }
        #expect(loader.starts.count == 2)
        #expect(loader.starts.last?.hadPart == true)
        #expect(store.download(id)?.downloadProgress == 42)
    }

    @Test func otherFileOfTheBroadcasterStartsFromTheBeginning() async throws {
        try await startAndLoad()
        manager.pause(id)
        try await wait { loader.parts == [id] }

        manager.loadShow = { show in TestShow.make(id: show.id, address: "https://example.org/other.mp4") }
        manager.resume(id)
        try await wait { status == .downloading }
        #expect(loader.starts.last == FakeLoader.Start(id: id, address: "https://example.org/other.mp4", wifiOnly: false, hadPart: false))
        #expect(store.download(id)?.downloadProgress == 0)
    }

    @Test func endedOnTheLockScreenIsPaused() async throws {
        try await startAndLoad()
        loader.running = []
        loader.onEvent(id, .endedByUser)
        #expect(status == .paused)
    }

    @Test func pausedDownloadStaysPausedWhenTheSystemEndsIt() async throws {
        await manager.restore()
        try await startAndLoad()
        manager.pause(id)
        try await wait { loader.running.isEmpty }
        loader.onEvent(id, .interrupted)
        try await Task.sleep(for: .milliseconds(50))

        #expect(status == .paused)
        #expect(loader.starts.count == 1)
    }

    // MARK: Failed

    @Test(arguments: [429, 503])
    func busyServerIsAskedAgainAndThePartStays(statusCode: Int) async throws {
        try await startAndLoad()
        loader.error = HTTPClient.StatusError(statusCode: statusCode)
        loader.fail(id, HTTPClient.StatusError(statusCode: statusCode))
        try await wait { status == .failed }

        // The first one and three more
        #expect(loader.starts.count == 4)
        #expect(store.download(id)?.downloadError == .connection)
        #expect(loader.parts == [id])

        loader.error = nil
        manager.resume(id)
        try await wait { status == .downloading }
        #expect(loader.starts.last?.hadPart == true)
        #expect(store.download(id)?.downloadError == nil)
    }

    @Test func busyServerCanAskForMoreTimeButNotForEver() {
        func delay(_ seconds: TimeInterval) -> Duration? {
            DownloadConditions.live.delay(beforeRetry: 0, after: HTTPClient.StatusError(statusCode: 429, retryAfter: seconds))
        }
        #expect(delay(1) == .seconds(5))
        #expect(delay(60) == .seconds(60))
        #expect(delay(1_000_000) == .seconds(900))
        #expect(DownloadConditions.live.delay(beforeRetry: 3, after: URLError(.timedOut)) == nil)
    }

    @Test func removedVideoFailsAtOnce() async throws {
        try await startAndLoad()
        loader.fail(id, HTTPClient.StatusError(statusCode: 404), keepsPart: false)

        #expect(status == .failed)
        #expect(store.download(id)?.downloadError == .gone)
    }

    /// After days without network the saved address can be too old.
    @Test func oldAddressIsAskedForAgain() async throws {
        save(.waitingForInternet, id: id)
        manager.loadShow = { show in TestShow.make(id: show.id, address: "https://example.org/new.mp4") }
        await manager.restore()
        try await wait { loader.starts.count == 1 }

        loader.fail(id, HTTPClient.StatusError(statusCode: 403), keepsPart: false)
        try await wait { loader.starts.last?.address == "https://example.org/new.mp4" }
        loader.fail(id, HTTPClient.StatusError(statusCode: 403), keepsPart: false)
        #expect(status == .failed)
        #expect(store.download(id)?.downloadError == .blocked)
    }

    @Test func uselessPartIsThrownAwayOnce() async throws {
        save(.queued, id: id)
        loader.parts = [id]
        await manager.restore()
        try await wait { loader.starts.map(\.hadPart) == [true] }

        loader.fail(id, URLError(.cannotOpenFile))
        try await wait { loader.starts.map(\.hadPart) == [true, false] }
        #expect(status?.isUnfinished == true)
    }

    // MARK: Start of the app

    @Test func afterARestartEverythingShowsTheTruth() async throws {
        let ids = (running: "running", ended: "ended", paused: "paused", failed: "failed", done: "done")
        save(.downloading, id: ids.running)
        save(.downloading, id: ids.ended)
        save(.paused, id: ids.paused)
        save(.failed, id: ids.failed)
        save(.downloading, id: ids.done)
        loader.running = [ids.running, ids.done, "deleted"]
        loader.parts = [ids.ended]
        let file = try makeFile(bytes: 5)
        loader.reportsAtRestore = { [loader] in loader.finish(ids.done, at: file) }

        await manager.restore()
        try await wait { loader.running == [ids.running, ids.ended] }

        #expect(loader.starts.map(\.id) == [ids.ended])
        #expect(loader.starts.first?.hadPart == true)
        #expect(loader.cancelled.contains("deleted"))
        #expect(store.download(ids.running)?.downloadStatus == .downloading)
        #expect(store.download(ids.paused)?.downloadStatus == .paused)
        #expect(store.download(ids.failed)?.downloadStatus == .failed)
        #expect(store.download(ids.done)?.downloadStatus == .completed)
        manager.deleteDownload(apiId: ids.done)
    }

    @Test func downloadDeletedBeforeTheSystemAnswersIsEnded() async throws {
        save(.downloading, id: id)
        loader.running = [id]
        loader.reportsAtRestore = { [manager, id] in manager.deleteDownload(apiId: id) }
        // The loader does not know it yet, only the system does
        loader.isDeafToCancel = true

        await manager.restore()

        #expect(loader.running.isEmpty)
    }

    /// The user has closed the app in the app switcher, then the system ends its downloads.
    @Test func closedAppGoesOnAtTheNextStart() async throws {
        save(.downloading, id: id)
        loader.parts = [id]
        loader.reportsAtRestore = { [loader, id] in loader.onEvent(id, .interrupted) }

        await manager.restore()
        try await wait { status == .downloading && loader.running == [id] }
        #expect(loader.starts.map(\.hadPart) == [true])
    }

    @Test func downloadOfTheAppItselfWaitsUntilItIsOpenedAgain() async throws {
        await manager.restore()
        try await startAndLoad()
        device.isAppActive = false
        await loader.stop(id)
        loader.onEvent(id, .interrupted)
        #expect(status == .queued)
        #expect(loader.running.isEmpty)

        device.isAppActive = true
        manager.conditionsChanged()
        try await wait { loader.running == [id] }
        #expect(loader.starts.last?.hadPart == true)
    }

    // MARK: Missing file

    @Test func deletedFileIsShownAndCanBeLoadedAgain() async throws {
        try await startAndLoad()
        let file = try makeFile(bytes: 1000)
        loader.finish(id, at: file)
        try await wait { store.download(id)?.downloadedBytes == 1000 }

        try FileManager.default.removeItem(at: file)
        manager.checkFiles()
        #expect(status == .fileMissing)
        #expect(store.download(id)?.isPlayable == false)

        // It can come back, for example with a backup of the app data
        try Data(count: 1000).write(to: file)
        manager.checkFiles()
        #expect(status == .completed)

        // Half a file is no video
        try Data(count: 500).write(to: file)
        manager.checkFiles()
        #expect(status == .fileMissing)

        manager.resume(id)
        try await wait { status == .downloading }
        #expect(!FileManager.default.fileExists(atPath: file.path))
        #expect(store.download(id)?.downloadProgress == 0)
    }
}

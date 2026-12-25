import Foundation
import Testing
@testable import Zapp

/// The loader of files with made up servers. What the system does in its own process can only be tried on a device.
@MainActor
struct FileDownloadsTests {
    @MainActor
    private final class Report {
        var events: [VideoLoadingEvent] = []
        var file: URL?

        var error: (any Error)? {
            for case .failed(let error) in events { return error }
            return nil
        }
        var isInterrupted: Bool { events.contains { if case .interrupted = $0 { true } else { false } } }
        var isFinished: Bool { events.contains { if case .finished = $0 { true } else { false } } }
    }

    private let report = Report()

    private let defaults = UserDefaults(suiteName: UUID().uuidString)!

    /// The system is given up after three quiet checks, so only tests that want to see that check often.
    private func makeDownloads(background: URLProtocol.Type = AnsweringServer.self, checkInterval: Duration = .seconds(60)) -> FileDownloads {
        let downloads = FileDownloads(
            makeConfiguration: { inBackground, _ in
                let configuration = URLSessionConfiguration.ephemeral
                configuration.protocolClasses = [inBackground ? background : AnsweringServer.self]
                return configuration
            },
            isReady: { true },
            checkInterval: checkInterval,
            defaults: defaults
        )
        downloads.onEvent = { [report] _, event in
            report.events.append(event)
            if case .location(let file) = event { report.file = file }
        }
        return downloads
    }

    private func download(_ path: String) -> PersistedMediathekShow {
        PersistedMediathekShow(show: TestShow.make(id: UUID().uuidString, address: "https://files.test/\(path)"))
    }

    @Test func fileIsMovedToTheDocuments() async throws {
        let downloads = makeDownloads(), video = download("video.mp4")
        #expect(await downloads.expectedBytes(of: video) == 4)
        try await downloads.start(video, wifiOnly: false)
        try await wait { report.isFinished }

        let file = try #require(report.file)
        #expect(try Data(contentsOf: file) == Data([1, 2, 3, 4]))
        #expect(!downloads.isRunning(video.apiId))
        #expect(downloads.goesOnWithoutApp)
        #expect(defaults.bool(forKey: "backgroundDownloadsWork"))
        try FileManager.default.removeItem(at: file)
    }

    @Test func busyServerIsNoVideo() async throws {
        try await makeDownloads().start(download("busy"), wifiOnly: false)
        try await wait { report.error != nil }

        #expect(report.error as? HTTPClient.StatusError == HTTPClient.StatusError(statusCode: 503, retryAfter: 7))
        #expect(report.file == nil)
    }

    @Test func pageOfAHotelIsNoVideo() async throws {
        try await makeDownloads().start(download("page"), wifiOnly: false)
        try await wait { report.error != nil }

        #expect(report.error.map { DownloadError($0) } == .connection)
        #expect(report.file == nil)
    }

    @Test func systemThatDoesNothingIsReplaced() async throws {
        try await expectReplacement(of: SilentServer.self)
    }

    @Test func systemThatRefusesIsReplaced() async throws {
        try await expectReplacement(of: RefusingServer.self)
    }

    /// The others of the system go on, and it stays in use.
    @Test(arguments: [false, true])
    func lostNetworkIsNoReasonToReplaceTheSystem(hasWorked: Bool) async throws {
        defaults.set(hasWorked, forKey: "backgroundDownloadsWork")
        let downloads = makeDownloads(background: OfflineServer.self)
        let other = download("other.mp4")
        try await downloads.start(other, wifiOnly: false)
        try await downloads.start(download("offline"), wifiOnly: false)
        try await wait { report.error != nil }

        #expect(downloads.goesOnWithoutApp)
        #expect(downloads.isRunning(other.apiId))
        #expect(!report.isInterrupted)
        #expect(defaults.bool(forKey: "backgroundDownloadsWork") == hasWorked)
        downloads.cancel(other.apiId)
    }

    private func expectReplacement(of background: URLProtocol.Type) async throws {
        let downloads = makeDownloads(background: background, checkInterval: .milliseconds(50)), video = download("video.mp4")
        try await downloads.start(video, wifiOnly: false)
        try await wait { report.isInterrupted }
        #expect(!downloads.goesOnWithoutApp)
        #expect(!defaults.bool(forKey: "backgroundDownloadsWork"))
        #expect(!downloads.isRunning(video.apiId))

        try await downloads.start(video, wifiOnly: false)
        try await wait { report.isFinished }
        try FileManager.default.removeItem(at: #require(report.file))
    }

    /// Otherwise the system takes the part over and throws it away.
    @Test(arguments: [false, true])
    func partOnlyGoesToASystemThatHasLoadedBefore(hasWorked: Bool) async throws {
        defaults.set(hasWorked, forKey: "backgroundDownloadsWork")
        var usedBackground: [Bool] = []
        let downloads = FileDownloads(
            makeConfiguration: { inBackground, _ in
                usedBackground.append(inBackground)
                let configuration = URLSessionConfiguration.ephemeral
                configuration.protocolClasses = [SilentServer.self]
                return configuration
            },
            isReady: { false }, checkInterval: .seconds(10), defaults: defaults
        )
        let video = download("video.mp4")
        let folder = URL.applicationSupportDirectory.appending(path: "Downloads")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let part = try PropertyListSerialization.data(fromPropertyList: ["NSURLSessionResumeInfoVersion": 2], format: .xml, options: 0)
        try part.write(to: folder.appending(path: DownloadThumbnailStore.fileName(for: video.apiId) + ".part"))

        try await downloads.start(video, wifiOnly: false)
        #expect(usedBackground == [hasWorked])
        downloads.cancel(video.apiId)
        #expect(!downloads.hasPart(of: video))
    }

    @Test func endedDownloadReportsNothing() async throws {
        let downloads = makeDownloads(background: SilentServer.self, checkInterval: .milliseconds(50)), video = download("video.mp4")
        try await downloads.start(video, wifiOnly: false)
        downloads.cancel(video.apiId)
        try await Task.sleep(for: .milliseconds(300))

        #expect(report.events.isEmpty)
        #expect(downloads.goesOnWithoutApp)
    }
}

private class SilentServer: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {}
    override func stopLoading() {}
}

private final class RefusingServer: SilentServer {
    override func startLoading() { client?.urlProtocol(self, didFailWithError: URLError(.unknown)) }
}

/// Only loses one of them.
private final class OfflineServer: SilentServer {
    override func startLoading() {
        guard request.url?.lastPathComponent == "offline" else { return }
        client?.urlProtocol(self, didFailWithError: URLError(.networkConnectionLost))
    }
}

private final class AnsweringServer: SilentServer {
    override func startLoading() {
        guard let url = request.url else { return }
        let (statusCode, headers): (Int, [String: String]) = switch url.lastPathComponent {
        case "busy": (503, ["Retry-After": "7", "Content-Type": "text/html"])
        case "page": (200, ["Content-Type": "text/html"])
        default: (200, ["Content-Type": "video/mp4", "Content-Length": "4"])
        }
        guard let response = HTTPURLResponse(url: url, statusCode: statusCode, httpVersion: "HTTP/1.1", headerFields: headers) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        if request.httpMethod != "HEAD" { client?.urlProtocol(self, didLoad: Data([1, 2, 3, 4])) }
        client?.urlProtocolDidFinishLoading(self)
    }
}

import Foundation
import Testing
@testable import Zapp

/// Loads nothing, the tests say what happens.
@MainActor
final class FakeLoader: VideoLoading {
    struct Start: Equatable {
        let id: String
        let address: String?
        let wifiOnly: Bool
        let hadPart: Bool
    }

    var onEvent: (String, VideoLoadingEvent) -> Void = { _, _ in }
    var goesOnWithoutApp = false
    var running: Set<String> = []
    var parts: Set<String> = []
    var bytes: Int64?
    /// Every start fails with it.
    var error: (any Error)?
    /// The first request about the size gets no answer as long as this is true.
    var isHeld = false
    /// What the system reports as soon as the app asks for the downloads that are left.
    var reportsAtRestore: () async -> Void = {}
    /// A download of the system that this loader has not found yet can not be cancelled.
    var isDeafToCancel = false
    private(set) var starts: [Start] = []
    private(set) var cancelled: [String] = []

    func restore(isWanted: (String) -> Bool) async {
        await reportsAtRestore()
        cancelled += running.filter { !isWanted($0) }
        running = running.filter(isWanted)
    }

    func isRunning(_ showId: String) -> Bool { running.contains(showId) }
    func hasPart(of download: PersistedMediathekShow) -> Bool { parts.contains(download.apiId) }

    func expectedBytes(of download: PersistedMediathekShow) async -> Int64? {
        while isHeld { try? await Task.sleep(for: .milliseconds(5)) }
        return bytes
    }

    func start(_ download: PersistedMediathekShow, wifiOnly: Bool) async throws {
        try Task.checkCancellation()
        starts.append(Start(
            id: download.apiId, address: download.show.downloadAddress(for: download.qualityToLoad),
            wifiOnly: wifiOnly, hadPart: parts.contains(download.apiId)
        ))
        if let error { throw error }
        running.insert(download.apiId)
    }

    func stop(_ showId: String) async {
        if running.remove(showId) != nil { parts.insert(showId) }
    }

    func cancel(_ showId: String) {
        if !isDeafToCancel { running.remove(showId) }
        parts.remove(showId)
        cancelled.append(showId)
    }

    // MARK: What the system would do

    func fail(_ showId: String, _ error: any Error, keepsPart: Bool = true) {
        running.remove(showId)
        if keepsPart { parts.insert(showId) }
        onEvent(showId, .failed(error))
    }

    func finish(_ showId: String, at file: URL) {
        running.remove(showId)
        parts.remove(showId)
        onEvent(showId, .location(file))
        onEvent(showId, .finished)
    }
}

/// The device a download runs on.
@MainActor
final class FakeDevice {
    var connection = NetworkMonitor.ConnectionType.wifi
    var wifiOnly = false
    var freeBytes: Int64 = 100_000_000_000
    var isAppActive = true

    var conditions: DownloadConditions {
        DownloadConditions(
            connection: { self.connection },
            wifiOnly: { self.wifiOnly },
            freeBytes: { self.freeBytes },
            isAppActive: { self.isAppActive },
            retryDelays: [.zero, .zero, .zero]
        )
    }
}

@MainActor
func wait(until condition: () -> Bool) async throws {
    for _ in 0..<300 where !condition() { try await Task.sleep(for: .milliseconds(10)) }
    #expect(condition())
}

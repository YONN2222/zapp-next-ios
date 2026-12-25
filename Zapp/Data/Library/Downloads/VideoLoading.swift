import Foundation

enum VideoLoadingEvent {
    /// Where the video is stored.
    case location(URL)
    /// Bytes that have arrived, and how many there are if the server says so.
    case loaded(bytes: Int64, of: Int64?)
    /// From 0 to 1, streams do not know their size.
    case progress(Double)
    case finished
    case failed(any Error)
    /// Ended by the system although nothing is wrong. It can go on as soon as the app is open.
    case interrupted
    /// The user ended it outside of the app.
    case endedByUser
}

/// Loads videos, one implementation for files and one for streams. Tests replace it.
/// It never decides whether something may be loaded, `DownloadManager` does that.
@MainActor
protocol VideoLoading: AnyObject {
    /// Gets the id of the show.
    var onEvent: (String, VideoLoadingEvent) -> Void { get set }
    /// Started ones wait for the network by themselves and go on while the app is closed.
    var goesOnWithoutApp: Bool { get }
    /// Finds the downloads again that the system went on with while the app was closed, and ends those nobody wants.
    func restore(isWanted: (String) -> Bool) async
    func isRunning(_ showId: String) -> Bool
    /// Whether something is loaded that `start` goes on with.
    func hasPart(of download: PersistedMediathekShow) -> Bool
    func expectedBytes(of download: PersistedMediathekShow) async -> Int64?
    func start(_ download: PersistedMediathekShow, wifiOnly: Bool) async throws
    /// Keeps the loaded part.
    func stop(_ showId: String) async
    /// Forgets the loaded part. A video whose location is known stays.
    func cancel(_ showId: String)
}

/// Waits until nothing has happened three times in a row although the download could go on.
/// Returns false as soon as something happens.
@MainActor
func staysStill(every interval: Duration, isReady: () -> Bool, isStill: () -> Bool) async -> Bool {
    var quietChecks = 0
    while quietChecks < 3 {
        try? await Task.sleep(for: interval)
        guard isStill() else { return false }
        quietChecks = isReady() ? quietChecks + 1 : 0
    }
    return true
}

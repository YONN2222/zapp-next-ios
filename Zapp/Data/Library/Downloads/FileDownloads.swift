import Combine
import UIKit

/// Loads video files. The system does it in its own process, so they go on while the app is closed.
/// Where that does not work, for example in some setups of LiveContainer, the app loads them itself while it is open.
@MainActor
final class FileDownloads: NSObject, VideoLoading {
    private struct Running {
        let task: URLSessionDownloadTask
        let inBackground: Bool
        var hadPart = false
        var lastReport = Date.distantPast
    }

    static let shared = FileDownloads(
        makeConfiguration: FileDownloads.configuration,
        isReady: { DownloadConditions.live.isAppActive() && DownloadConditions.live.networkWait == nil },
        checkInterval: .seconds(10)
    )

    var onEvent: (String, VideoLoadingEvent) -> Void = { _, _ in }
    /// By the identifier of the session. Has to be called when the system started the app only to hear about finished downloads.
    var onBackgroundEventsDone: [String: () -> Void] = [:]
    /// False once the system has turned out not to load anything for this app. Tried again with every start of the app.
    private(set) var goesOnWithoutApp = true

    private let makeConfiguration: (_ inBackground: Bool, _ wifiOnly: Bool) -> URLSessionConfiguration
    private let isReady: () -> Bool
    private let checkInterval: Duration
    private let defaults: UserDefaults
    private var sessions: [String: URLSession] = [:]
    private var running: [String: Running] = [:]
    /// Stopped ones whose part is not saved yet.
    private var stopping: Set<String> = []
    /// The system calls an answer like "not found" a finished download.
    private var badAnswers: [URLSessionTask: any Error] = [:]
    private var isBackgroundProven = false {
        didSet { if isBackgroundProven && !hasEverWorked { hasEverWorked = true } }
    }
    /// Whether the system has ever loaded something for this app, also before a restart.
    private var hasEverWorked: Bool {
        get { defaults.bool(forKey: "backgroundDownloadsWork") }
        set { defaults.set(newValue, forKey: "backgroundDownloadsWork") }
    }
    private var backgroundCheck: Task<Void, Never>?
    private let backgroundTime = BackgroundTime()
    private var subscriptions = Set<AnyCancellable>()

    init(
        makeConfiguration: @escaping (_ inBackground: Bool, _ wifiOnly: Bool) -> URLSessionConfiguration,
        isReady: @escaping () -> Bool,
        checkInterval: Duration,
        defaults: UserDefaults = .standard
    ) {
        self.makeConfiguration = makeConfiguration
        self.isReady = isReady
        self.checkInterval = checkInterval
        self.defaults = defaults
        super.init()
        NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)
            .sink { [weak self] _ in self?.useLastSeconds() }
            .store(in: &subscriptions)
        NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)
            .sink { [weak self] _ in self?.backgroundTime.end() }
            .store(in: &subscriptions)
    }

    // MARK: Sessions

    static func configuration(inBackground: Bool, wifiOnly: Bool) -> URLSessionConfiguration {
        let configuration = inBackground ? URLSessionConfiguration.background(withIdentifier: identifier(wifiOnly: wifiOnly)) : .default
        configuration.allowsCellularAccess = !wifiOnly
        return configuration
    }

    /// The same after every start, otherwise the system does not give its downloads back.
    private static func identifier(wifiOnly: Bool) -> String {
        wifiOnly ? "com.yonn2222.Zapp.files.wifi" : "com.yonn2222.Zapp.files"
    }

    private func session(inBackground: Bool, wifiOnly: Bool) -> URLSession {
        let key = Self.identifier(wifiOnly: wifiOnly) + (inBackground ? "" : ".open")
        if let session = sessions[key] { return session }
        let session = URLSession(configuration: makeConfiguration(inBackground, wifiOnly), delegate: self, delegateQueue: .main)
        sessions[key] = session
        return session
    }

    // MARK: VideoLoading

    func restore(isWanted: (String) -> Bool) async {
        for wifiOnly in [false, true] {
            for case let task as URLSessionDownloadTask in await session(inBackground: true, wifiOnly: wifiOnly).allTasks
            where [.running, .suspended].contains(task.state) {
                if let id = task.taskDescription, isWanted(id), running[id] == nil {
                    running[id] = Running(task: task, inBackground: true)
                    watchBackground()
                } else if !running.values.contains(where: { $0.task === task }) {
                    end(task)
                }
            }
        }
    }

    func isRunning(_ showId: String) -> Bool { running[showId] != nil }

    func hasPart(of download: PersistedMediathekShow) -> Bool {
        FileManager.default.fileExists(atPath: Self.partURL(of: download.apiId).path)
    }

    func expectedBytes(of download: PersistedMediathekShow) async -> Int64? {
        guard let url = download.show.url(for: download.qualityToLoad) else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.httpMethod = "HEAD"
        let response = try? await session(inBackground: false, wifiOnly: false).data(for: request).1
        if let response = response as? HTTPURLResponse, response.statusCode == 200, response.expectedContentLength > 0 {
            return response.expectedContentLength
        }
        return download.show.size > 0 ? Int64(download.show.size) : nil
    }

    func start(_ download: PersistedMediathekShow, wifiOnly: Bool) async throws {
        guard let url = download.show.url(for: download.qualityToLoad) else { throw URLError(.badURL) }
        let id = download.apiId
        if let old = running.removeValue(forKey: id) { end(old.task) }

        let part = try? Data(contentsOf: Self.partURL(of: id))
        // Whoever gets a part takes it over, so it would be lost if the system then does nothing
        let inBackground = goesOnWithoutApp && (part == nil || hasEverWorked)
        let session = session(inBackground: inBackground, wifiOnly: wifiOnly)
        let task = if let part { session.downloadTask(withResumeData: part) } else { session.downloadTask(with: url) }
        task.taskDescription = id
        running[id] = Running(task: task, inBackground: inBackground, hadPart: part != nil)
        task.resume()
        watchBackground()
    }

    func stop(_ showId: String) async {
        guard let task = running.removeValue(forKey: showId)?.task else { return }
        guard task.countOfBytesReceived > 0 else { return end(task) }
        task.taskDescription = nil
        stopping.insert(showId)
        let part = await task.cancelByProducingResumeData()
        if stopping.remove(showId) != nil { save(part, of: showId) }
    }

    func cancel(_ showId: String) {
        if let task = running.removeValue(forKey: showId)?.task { end(task) }
        stopping.remove(showId)
        save(nil, of: showId)
    }

    /// Without a description nothing is reported about the task any more.
    private func end(_ task: URLSessionTask) {
        task.taskDescription = nil
        task.cancel()
    }

    // MARK: Loaded parts

    /// Only what the system needs to go on, the part itself lies in one of its folders.
    private static func partURL(of showId: String) -> URL {
        URL.applicationSupportDirectory.appending(path: "Downloads/\(DownloadThumbnailStore.fileName(for: showId)).part")
    }

    private func save(_ part: Data?, of showId: String) {
        let file = Self.partURL(of: showId)
        guard let part else {
            try? FileManager.default.removeItem(at: file)
            return
        }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? part.write(to: file, options: .atomic)
        try? file.excludeFromBackup()
    }

    // MARK: Without the system

    private func watchBackground() {
        guard backgroundCheck == nil, !isBackgroundProven, goesOnWithoutApp else { return }
        backgroundCheck = Task { [weak self, isReady, checkInterval] in
            let isStuck = await staysStill(every: checkInterval, isReady: isReady) {
                self.map { !$0.isBackgroundProven && $0.running.values.contains(where: \.inBackground) } ?? false
            }
            self?.backgroundCheck = nil
            if isStuck { self?.giveUpBackground() }
        }
    }

    private func giveUpBackground() {
        goesOnWithoutApp = false
        hasEverWorked = false
        Task { await interrupt(inBackground: true) }
    }

    /// Not the network or the server: the system can not load anything for this app.
    private func isSystemError(_ error: any Error) -> Bool {
        let codes: [URLError.Code] = [
            .unknown, .backgroundSessionRequiresSharedContainer, .backgroundSessionInUseByAnotherProcess, .backgroundSessionWasDisconnected
        ]
        if let code = (error as? URLError)?.code, codes.contains(code) { return true }
        // It can also have no place for the file, but not if that has worked before
        return switch DownloadError(error) {
        case .other: true
        case .storage: !hasEverWorked
        default: false
        }
    }

    /// Downloads of the app itself stop when it is suspended. Until then they go on, afterwards their part is saved.
    private func useLastSeconds() {
        guard running.values.contains(where: { !$0.inBackground }) else { return }
        backgroundTime.begin { [weak self] in await self?.interrupt(inBackground: false) }
    }

    /// Keeps what they have loaded.
    private func interrupt(inBackground: Bool) async {
        for (id, download) in running where download.inBackground == inBackground {
            // It can have ended while the one before was stopped
            guard running[id]?.task === download.task else { continue }
            await stop(id)
            onEvent(id, .interrupted)
        }
    }

    // MARK: Reports of the system

    /// Nil for a task that was ended, or whose show is already loaded again by a newer one.
    private func showId(of task: URLSessionTask) -> String? {
        guard let id = task.taskDescription else { return nil }
        if let current = running[id]?.task, current !== task { return nil }
        return id
    }

    /// At most twice a second.
    private func loaded(_ bytes: Int64, of expectedBytes: Int64, by task: URLSessionTask) {
        guard let id = showId(of: task) else { return }
        if running[id]?.inBackground != false { isBackgroundProven = true }
        guard Date().timeIntervalSince(running[id]?.lastReport ?? .distantPast) > 0.5 || bytes == expectedBytes else { return }
        running[id]?.lastReport = Date()
        onEvent(id, .loaded(bytes: bytes, of: expectedBytes > 0 ? expectedBytes : nil))
    }

    /// The file has to be moved before this returns, then the system deletes it.
    private func arrived(at temporaryURL: URL, by task: URLSessionTask) {
        guard let id = showId(of: task) else { return }
        if running[id]?.inBackground != false { isBackgroundProven = true }
        do {
            try checkAnswer(task.response)
            let videoURL = URL.documentsDirectory.appending(path: "\(DownloadThumbnailStore.fileName(for: id)).mp4")
            try? FileManager.default.removeItem(at: videoURL)
            try FileManager.default.moveItem(at: temporaryURL, to: videoURL)
            try? videoURL.excludeFromBackup()
            onEvent(id, .location(videoURL))
        } catch {
            badAnswers[task] = error
        }
    }

    private func checkAnswer(_ response: URLResponse?) throws {
        guard let response = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        guard (200..<300).contains(response.statusCode) else { throw HTTPClient.StatusError(response) }
        // The page of a hotel Wi-Fi is not the video
        if response.mimeType?.hasPrefix("text/") == true { throw URLError(.badServerResponse) }
    }

    private func ended(_ task: URLSessionTask, _ error: (any Error)?) {
        let badAnswer = badAnswers.removeValue(forKey: task)
        guard let id = showId(of: task) else { return }
        let urlError = error as? URLError
        let isEndedBySystem = urlError?.backgroundTaskCancelledReason != nil

        let ended = running.removeValue(forKey: id)
        if !running.values.contains(where: { !$0.inBackground }) { backgroundTime.end() }
        if let part = urlError?.downloadTaskResumeData { save(part, of: id) }

        if let error, let ended, ended.inBackground, !ended.hadPart, !isBackgroundProven, !isEndedBySystem, isSystemError(error) {
            giveUpBackground()
            onEvent(id, .interrupted)
        } else if let badAnswer {
            onEvent(id, .failed(badAnswer))
        } else if let error {
            onEvent(id, isEndedBySystem ? .interrupted : .failed(error))
        } else {
            save(nil, of: id)
            onEvent(id, .finished)
        }
    }
}

/// The sessions call these on the main queue, see `delegateQueue`.
extension FileDownloads: nonisolated URLSessionDownloadDelegate {
    nonisolated func urlSession(
        _ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64
    ) {
        MainActor.assumeIsolated { loaded(totalBytesWritten, of: totalBytesExpectedToWrite, by: downloadTask) }
    }

    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        MainActor.assumeIsolated { arrived(at: location, by: downloadTask) }
    }

    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        MainActor.assumeIsolated { ended(task, error) }
    }

    nonisolated func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        MainActor.assumeIsolated {
            guard let identifier = session.configuration.identifier else { return }
            onBackgroundEventsDone.removeValue(forKey: identifier)?()
        }
    }
}

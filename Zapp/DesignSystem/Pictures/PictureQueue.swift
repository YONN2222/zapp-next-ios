import Foundation

/// Asks every server for a few pictures at a time. ZDF refused everything after 32 pictures in two seconds,
/// and as long as somebody kept asking. All people of a household share one address.
actor PictureQueue {
    /// So many at once, then only as many per second.
    struct Pace {
        let burst: Double
        let perSecond: Double
    }

    struct Waiting {
        let url: URL
        /// Not on the screen yet, so it lets the others go first.
        var isAhead: Bool
        let start: CheckedContinuation<Void, any Error>
    }

    struct Server {
        var waiting: [Waiting] = []
        var running = 0
        /// One after the other as soon as it refused something.
        var limit = PictureQueue.requestsPerServer
        /// The first pause is short. If that was not enough, only a long one helps.
        var pause: TimeInterval
        var isPaused = false
        /// How many requests the pace allows right now, and since when.
        var allowed: Double
        var countedAt = Date()
    }

    static let requestsPerServer = 4
    static let paces = ["www.zdf.de": Pace(burst: 12, perSecond: 3)]
    /// Enough for about 9 minutes. Pictures nobody wants any more are dropped.
    private static let maximumAttempts = 5
    /// Compared with the first pause. Requests every 30 or 60 seconds kept the refusal of ZDF alive, 150 quiet seconds ended it.
    private static let longPause = 12.0

    private let client: HTTPClient
    private let pause: TimeInterval
    private let paces: [String: Pace]
    private(set) var servers: [String: Server] = [:]
    /// On their way, but nobody waits for them any more.
    private var unwanted: Set<URL> = []

    init(client: HTTPClient, pause: TimeInterval, paces: [String: Pace]) {
        self.client = client
        self.pause = pause
        self.paces = paces
    }

    func load(_ url: URL, isAhead: Bool) async throws -> Data {
        let host = url.host() ?? ""
        unwanted.remove(url)
        for attempt in 1... {
            try await waitForTurn(url, at: host, isAhead: isAhead)
            defer { leave(host) }
            do {
                let data = try await client.get(url)
                servers[host]?.pause = pause
                return data
            } catch let error as HTTPClient.StatusError where error.statusCode == 429 && attempt < Self.maximumAttempts {
                startPause(of: host, seconds: error.retryAfter)
                if unwanted.contains(url) { throw CancellationError() }
            }
        }
        throw HTTPClient.StatusError(statusCode: 429)
    }

    /// Somebody else wants a picture that is already asked for. Maybe it was only loaded ahead, and now it is on the screen.
    func want(_ url: URL, isAhead: Bool) {
        unwanted.remove(url)
        let host = url.host() ?? ""
        guard !isAhead, let index = servers[host]?.waiting.firstIndex(where: { $0.url == url }) else { return }
        servers[host]?.waiting[index].isAhead = false
    }

    /// Takes a picture out that nobody wants any more. False if it is already on its way, then it is finished and stored,
    /// so nobody has to ask for it again. Only if the server refuses it, it does not get another attempt.
    func drop(_ url: URL) -> Bool {
        let host = url.host() ?? ""
        guard let index = servers[host]?.waiting.firstIndex(where: { $0.url == url }) else {
            unwanted.insert(url)
            return false
        }
        servers[host]?.waiting.remove(at: index).start.resume(throwing: CancellationError())
        return true
    }

    private func waitForTurn(_ url: URL, at host: String, isAhead: Bool) async throws {
        try await withCheckedThrowingContinuation { (start: CheckedContinuation<Void, any Error>) in
            servers[host, default: Server(pause: pause, allowed: paces[host]?.burst ?? 0)].waiting.append(Waiting(url: url, isAhead: isAhead, start: start))
            startNext(at: host)
        }
    }

    private func leave(_ host: String) {
        servers[host]?.running -= 1
        startNext(at: host)
    }

    private func startNext(at host: String) {
        while let server = servers[host], !server.isPaused, server.running < server.limit, !server.waiting.isEmpty {
            if let pace = paces[host], !isAllowed(pace, at: host) { return }
            let index = server.waiting.firstIndex { !$0.isAhead } ?? 0
            servers[host]?.running += 1
            servers[host]?.waiting.remove(at: index).start.resume()
        }
    }

    /// Counts the request. If it is too early for another one, the queue goes on later.
    private func isAllowed(_ pace: Pace, at host: String) -> Bool {
        guard let server = servers[host] else { return false }
        let now = Date()
        let allowed = min(pace.burst, server.allowed + now.timeIntervalSince(server.countedAt) * pace.perSecond)
        servers[host]?.countedAt = now
        servers[host]?.allowed = allowed >= 1 ? allowed - 1 : allowed
        if allowed >= 1 { return true }
        Task {
            try? await Task.sleep(for: .seconds((1 - allowed) / pace.perSecond))
            startNext(at: host)
        }
        return false
    }

    /// `seconds` is what the server asks for itself.
    private func startPause(of host: String, seconds: TimeInterval?) {
        // Requests that ran at the same time are refused together, that is one pause
        guard let server = servers[host], !server.isPaused else { return }
        let length = max(seconds ?? 0, server.pause)
        servers[host]?.limit = 1
        servers[host]?.pause = pause * Self.longPause
        servers[host]?.isPaused = true
        Task {
            try? await Task.sleep(for: .seconds(length))
            servers[host]?.isPaused = false
            startNext(at: host)
        }
    }
}

import Foundation

/// Loads data for the catalog sources. Tests replace `load` to answer from fixtures.
nonisolated struct HTTPClient: Sendable {
    struct StatusError: Error, Equatable {
        let statusCode: Int
        /// How many seconds the server wants to be left alone.
        var retryAfter: TimeInterval?
    }

    var load: @Sendable (URLRequest) async throws -> Data

    /// Ends requests nobody can cancel, like the ZDF session that several pages wait for.
    static let live = resting(client(maximumSeconds: 10))
    /// The list of the classic mode is large and needs a little longer.
    static let classicList = resting(client(maximumSeconds: 15))
    /// A slow connection needs longer for a picture. It only ends early if nothing arrives any more.
    static let pictures = client(maximumSeconds: 60)

    private static func resting(_ client: HTTPClient) -> HTTPClient {
        let hosts = RefusedHosts()
        return HTTPClient { try await hosts.load($0, with: client.load) }
    }

    private static func client(maximumSeconds: TimeInterval) -> HTTPClient {
        // Some answers contain access tokens of the broadcasters, so nothing is kept on disk
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 10
        configuration.timeoutIntervalForResource = maximumSeconds
        let session = URLSession(configuration: configuration)
        return HTTPClient { request in
            let (data, response) = try await session.data(for: request)
            guard let response = response as? HTTPURLResponse else { throw StatusError(statusCode: 0) }
            guard (200..<300).contains(response.statusCode) else {
                throw StatusError(response)
            }
            return data
        }
    }

    /// The header holds seconds or a date like "Thu, 24 Dec 2026 06:00:00 GMT".
    static func seconds(fromRetryAfter header: String, now: Date = Date()) -> TimeInterval? {
        if let seconds = TimeInterval(header) { return seconds.isFinite ? max(0, seconds) : nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return formatter.date(from: header).map { max(0, $0.timeIntervalSince(now)) }
    }

    func get(_ url: URL) async throws -> Data {
        try await load(URLRequest(url: url))
    }
}

/// A server that refuses because of too many requests is left alone for a while, otherwise it refuses even longer.
/// The same times as for pictures.
actor RefusedHosts {
    private struct Refusal {
        let until: Date
        let error: HTTPClient.StatusError
    }

    private var refusals: [String: Refusal] = [:]

    func load(_ request: URLRequest, now: () -> Date = Date.init, with load: @Sendable (URLRequest) async throws -> Data) async throws -> Data {
        let host = request.url?.host() ?? ""
        let last = refusals[host]
        if let last, last.until > now() { throw last.error }
        do {
            let data = try await load(request)
            // An answer from before the refusal says nothing about it
            if last != nil { refusals[host] = nil }
            return data
        } catch let error as HTTPClient.StatusError where error.statusCode == 429 {
            let seconds = max(error.retryAfter ?? 0, last == nil ? 15 : 180)
            refusals[host] = Refusal(until: now().addingTimeInterval(seconds), error: error)
            throw error
        }
    }
}

nonisolated extension HTTPClient.StatusError {
    init(_ response: HTTPURLResponse) {
        let header = response.value(forHTTPHeaderField: "Retry-After")
        self.init(statusCode: response.statusCode, retryAfter: header.flatMap { HTTPClient.seconds(fromRetryAfter: $0) })
    }
}

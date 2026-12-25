import Foundation

/// Keeps the session in memory and loads it only once when several requests need it at the same time.
actor ZdfSessionStore {
    private let client: HTTPClient
    private var session: ZdfSession?
    private var loading: Task<ZdfSession, any Error>?

    init(client: HTTPClient) {
        self.client = client
    }

    func currentSession() async throws -> ZdfSession {
        if let session, session.expiresAt > Date() {
            return session
        }
        if let loading {
            return try await loading.value
        }

        let client = client
        let task = Task { try await Self.load(with: client) }
        loading = task
        defer { loading = nil }

        let loaded = try await task.value
        session = loaded
        return loaded
    }

    /// Forgets a session the server rejected, unless another request has already replaced it.
    func discard(_ rejected: ZdfSession) {
        if session?.apiToken == rejected.apiToken, session?.videoToken == rejected.videoToken {
            session = nil
        }
    }

    private static func load(with client: HTTPClient) async throws -> ZdfSession {
        var request = URLRequest(url: URL(string: "https://www.zdf.de/")!)
        // A cached page would bring back the rejected tokens
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let data = try await client.load(request)
        return try ZdfSession(homePage: String(decoding: data, as: UTF8.self))
    }
}

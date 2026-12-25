import Foundation

nonisolated extension URL {
    /// What somebody types in, "cloud.example.org" is enough. Nil if it is no address or not a safe one.
    static func cloud(_ text: String) -> URL? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var address = URLComponents(string: text.contains("://") ? text : "https://" + text),
              address.scheme?.lowercased() == "https", let host = address.host, !host.isEmpty,
              !host.contains(where: { $0 == "%" || $0.isWhitespace }) else { return nil }
        address.scheme = "https"
        address.user = nil
        address.password = nil
        address.query = nil
        address.fragment = nil
        return address.url
    }

    /// The same for "https://Example.org" and "https://example.org:443/".
    var comparableAddress: String {
        let folders = path(percentEncoded: false).split(separator: "/").joined(separator: "/")
        return "\(host()?.lowercased() ?? ""):\(port ?? 443)/\(folders)"
    }

    /// Whoever answers for the server must not be able to send the password or the token somewhere else.
    fileprivate init?(_ text: String?, onHostOf server: URL) {
        guard let url = text.flatMap({ URL(string: $0) }), url.scheme == "https",
              url.host()?.lowercased() == server.host()?.lowercased(), url.port ?? 443 == server.port ?? 443 else { return nil }
        self = url
    }
}

/// Login Flow v2 of Nextcloud: the user signs in on a page of the server, and the app only gets a password of its own.
/// See https://docs.nextcloud.com/server/latest/developer_manual/client_apis/LoginFlow
nonisolated struct NextcloudLogin: Sendable {
    nonisolated struct Session: Sendable {
        /// Page on which the user signs in.
        let loginUrl: URL
        let server: URL
        let pollUrl: URL
        /// Only known to this app and the server.
        let token: String
    }

    let client: SyncClient
    var timeBetweenQuestions = Duration.seconds(2)
    /// The server forgets the sign-in after this time.
    var longestWait = Duration.seconds(20 * 60)

    func start(_ address: URL) async throws -> Session {
        // Somebody can have copied the address of one of the pages
        let path = address.path(percentEncoded: true).replacing(#/\/(index\.php|apps|login|s)(\/.*)?$/#, with: "/")
        guard var components = URLComponents(url: address, resolvingAgainstBaseURL: false) else { throw SyncProblem.address }
        components.percentEncodedPath = path
        guard let server = components.url else { throw SyncProblem.address }

        var request = URLRequest(url: server.appending(path: "index.php/login/v2"))
        request.httpMethod = "POST"
        let answer = try await loadJSON(request)
        let poll = answer?["poll"]?.asObject
        // The page can belong to another service for signing in, but it has to be a safe one
        guard let token = poll?["token"]?.asText, let pollUrl = URL(poll?["endpoint"]?.asText, onHostOf: server),
              let loginUrl = answer?["login"]?.asText.flatMap({ URL(string: $0) }), loginUrl.scheme == "https",
              loginUrl.host() != nil else { throw SyncProblem.address }
        return Session(loginUrl: loginUrl, server: server, pollUrl: pollUrl, token: token)
    }

    /// Nil if the user has not signed in for a long time.
    func waitForAccount(_ session: Session) async throws -> SyncAccount? {
        var request = URLRequest(url: session.pollUrl)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let token = session.token.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? session.token
        request.httpBody = Data("token=\(token)".utf8)

        let end = ContinuousClock.now + longestWait
        while ContinuousClock.now < end {
            try await Task.sleep(for: timeBetweenQuestions)
            let answer: [String: JSONValue]?
            do {
                answer = try await loadJSON(request)
            } catch where error is URLError || error as? SyncProblem == .server {
                // The device can be offline or the server busy for a moment while the page is open
                continue
            }
            if let answer { return try await account(answer, server: session.server) }
        }
        return nil
    }

    /// Makes the password useless. It does not matter if that fails, the user can do it in the cloud too.
    func signOut(_ account: SyncAccount) async {
        guard let server = account.nextcloudUrl else { return }
        _ = try? await client.send(request(server, "ocs/v2.php/core/apppassword", account, method: "DELETE"))
    }

    private func account(_ answer: [String: JSONValue], server: URL) async throws -> SyncAccount {
        guard let server = URL(answer["server"]?.asText, onHostOf: server), let name = answer["loginName"]?.asText,
              let password = answer["appPassword"]?.asText else { throw SyncProblem.address }

        let account = SyncAccount(folderUrl: server, name: name, password: password, nextcloudUrl: server)
        do {
            // The folder has the id of the user, who can also sign in with a mail address
            let folder = "remote.php/dav/files/" + (try await loadUserId(server, account))
            return SyncAccount(folderUrl: server.appending(path: folder), name: name, password: password, nextcloudUrl: server)
        } catch {
            // In a task of its own, because this one can be cancelled
            await Task { await signOut(account) }.value
            // The answer with the password comes only once, so asking again would never end
            throw error is URLError ? SyncProblem.offline : error
        }
    }

    private func loadUserId(_ server: URL, _ account: SyncAccount) async throws -> String {
        var request = request(server, "ocs/v2.php/cloud/user", account)
        request.url?.append(queryItems: [URLQueryItem(name: "format", value: "json")])
        let answer = try await loadJSON(request)
        guard let id = answer?["ocs"]?.asObject?["data"]?.asObject?["id"]?.asText, !id.isEmpty,
              !id.contains("/"), id != "..", id != "." else { throw SyncProblem.address }
        return id
    }

    private func request(_ server: URL, _ path: String, _ account: SyncAccount, method: String = "GET") -> URLRequest {
        var request = account.request(server.appending(path: path), method: method)
        request.setValue("true", forHTTPHeaderField: "OCS-APIRequest")
        return request
    }

    /// Nil if there is nothing (yet).
    private func loadJSON(_ request: URLRequest) async throws -> [String: JSONValue]? {
        let answer = try await client.send(request)
        if answer.status == 404 { return nil }
        try answer.check()
        // Otherwise it is for example the web page of something else
        guard let object = try? JSONValue(data: answer.data).asObject else { throw SyncProblem.address }
        return object
    }
}

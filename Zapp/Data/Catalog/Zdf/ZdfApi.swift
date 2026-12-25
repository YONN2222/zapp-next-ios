import Foundation
import OSLog

/// Requests to api.zdf.de with the tokens of the website.
nonisolated struct ZdfApi: Sendable {
    private let client: HTTPClient
    private let sessions: ZdfSessionStore

    init(client: HTTPClient) {
        self.client = client
        sessions = ZdfSessionStore(client: client)
    }

    func homeCanonical() async throws -> String {
        try await sessions.currentSession().homeCanonical
    }

    /// `variables` gets the session because some queries need values from it.
    func query<Root: Decodable>(
        _ query: String,
        as type: Root.Type,
        variables: (ZdfSession) -> [String: Any]
    ) async throws -> Root {
        let data = try await withSession { session in
            var request = try authorizedRequest("https://api.zdf.de/graphql", token: session.apiToken)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "content-type")
            request.setValue(session.appId, forHTTPHeaderField: "zdf-app-id")
            request.httpBody = try JSONSerialization.data(
                withJSONObject: ["query": query, "variables": variables(session)]
            )
            return try await client.load(request)
        }

        let response = try JSONDecoder().decode(ZdfGraphQlResponse<Root>.self, from: data)
        let messages = (response.errors ?? []).compactMap(\.message).joined(separator: "; ")

        // GraphQL can answer with status 200 and only errors. With data, the rest is still usable.
        guard let root = response.data?.values.compactMap({ $0 }).first else {
            throw ZdfError("ZDF answered without data: \(messages)")
        }
        if response.errors?.isEmpty == false {
            zdfLog.error("ZDF answered with errors: \(messages)")
        }
        return root
    }

    func streams(ptmdTemplate: String) async throws -> ZdfPtmd {
        // Anything else could send the token to another host
        guard ptmdTemplate.hasPrefix("/") else {
            throw ZdfError("ZDF answered with an unexpected stream address.")
        }

        let data = try await withSession { session in
            let path = ptmdTemplate.replacingOccurrences(of: "{playerId}", with: session.playerId)
            return try await client.load(authorizedRequest("https://api.zdf.de" + path, token: session.videoToken))
        }
        return try JSONDecoder().decode(ZdfPtmd.self, from: data)
    }

    /// Runs the request once more with new tokens if the server rejects the current ones.
    private func withSession(_ request: (ZdfSession) async throws -> Data) async throws -> Data {
        let session = try await sessions.currentSession()
        do {
            return try await request(session)
        } catch let error as HTTPClient.StatusError where error.statusCode == 401 || error.statusCode == 403 {
            await sessions.discard(session)
            return try await request(try await sessions.currentSession())
        }
    }

    private func authorizedRequest(_ address: String, token: String) throws -> URLRequest {
        guard let url = URL(string: address) else {
            throw ZdfError("ZDF answered with an unreadable stream address.")
        }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "api-auth")
        request.cachePolicy = .reloadIgnoringLocalCacheData
        return request
    }
}

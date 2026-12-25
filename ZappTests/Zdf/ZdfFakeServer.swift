import Foundation
@testable import Zapp

/// Answers like ZDF. Every read of the home page hands out new made up tokens.
actor ZdfFakeServer {
    struct Request {
        let url: URL
        let token: String?
        /// First line of the GraphQL query, for example "Search". Empty for stream requests.
        let query: String
        /// The GraphQL variables as JSON with sorted keys.
        let variables: String

        func has(_ text: String) -> Bool {
            variables.contains(text)
        }
    }

    private(set) var homePageLoads = 0
    private(set) var requests: [Request] = []
    private let expiresAt: String
    private let api: @Sendable (Request) throws -> Data

    init(expiresAt: String = "2099-01-01T00:00:00+01:00", api: @escaping @Sendable (Request) throws -> Data) {
        self.expiresAt = expiresAt
        self.api = api
    }

    nonisolated var source: ZdfSource {
        ZdfSource(client: HTTPClient { request in try await self.respond(to: request) })
    }

    private func respond(to request: URLRequest) async throws -> Data {
        guard let url = request.url else { throw URLError(.badURL) }
        if url.host() == "www.zdf.de" {
            homePageLoads += 1
            let page = homePage(number: homePageLoads)
            // Gives other requests the chance to ask for tokens while these are on the way
            try await Task.sleep(for: .milliseconds(50))
            return page
        }

        let body = try request.httpBody.map { try JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? nil
        let query = (body?["query"] as? String)?.split(whereSeparator: { " (".contains($0) }).dropFirst().first
        let variableObject = body?["variables"]
        let variables = try variableObject.map {
            String(decoding: try JSONSerialization.data(withJSONObject: $0, options: .sortedKeys), as: UTF8.self)
        }
        let received = Request(
            url: url,
            token: request.value(forHTTPHeaderField: "api-auth"),
            query: query.map(String.init) ?? "",
            variables: variables ?? ""
        )
        requests.append(received)
        return try api(received)
    }

    /// The values sit in a script with escaped quotes, like on the real page.
    private func homePage(number: Int) -> Data {
        let script = """
        {"videoToken":{"apiToken":"fake-video-\(number)","expiresAt":"\(expiresAt)"},\
        "appToken":{"apiToken":"fake-api-\(number)","expiresAt":"\(expiresAt)"},\
        "contentAggregator":{"appId":"ffw-mt-web-fake"},"appId":"zdf-web-fake",\
        "ptmdPlayerId":"ngplayer_2_5","collection":{"canonical":"fake-startseite"}}
        """
        return Data("<script>\(script.replacingOccurrences(of: "\"", with: "\\\""))</script>".utf8)
    }

    /// A recorded answer with some values replaced.
    static func fixture(_ name: String, replacing changes: [String: String] = [:]) throws -> Data {
        var text = String(decoding: try Fixture.data(name), as: UTF8.self)
        for (old, new) in changes {
            guard text.contains(old) else { throw CocoaError(.keyValueValidation) }
            text = text.replacingOccurrences(of: old, with: new)
        }
        return Data(text.utf8)
    }

    static func answer(_ root: String, _ json: String) -> Data {
        Data("{\"data\":{\"\(root)\":\(json)}}".utf8)
    }
}

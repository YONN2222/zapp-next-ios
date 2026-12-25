import Foundation

/// The requests to phoenix. No key or login is needed.
nonisolated struct PhoenixAPI: Sendable {
    static let baseUrl = "https://www.phoenix.de"

    let client: HTTPClient

    /// A show, the list of all shows or search results. `path` starts with a slash.
    func page(_ path: String) async throws -> PhoenixPage {
        try await client.decoded(from: Self.baseUrl + path)
    }

    func article(_ id: String) async throws -> PhoenixArticle {
        try await client.decoded(from: "\(Self.baseUrl)/response/id/\(id)")
    }

    func videoDetails(_ videoId: Int) async throws -> PhoenixVideoDetails {
        try await client.decoded(from: "\(Self.baseUrl)/php/mediaplayer/data/beitrags_details.php?id=\(videoId)")
    }

    func streams(of details: PhoenixVideoDetails) async throws -> (ptmd: ZdfPtmd, restrictions: PhoenixRestrictions) {
        guard let template = details.mainVideoContent?.target?.ptmdTemplate else {
            throw PhoenixError.noVideo
        }
        let address = template.replacingOccurrences(of: "{playerId}", with: "ngplayer_2_3")
        guard let url = URL(string: address), url.scheme == "https" else {
            throw URLError(.badURL)
        }
        let data = try await client.get(url)
        let decoder = JSONDecoder()
        return (
            try decoder.decode(ZdfPtmd.self, from: data),
            try decoder.decode(PhoenixRestrictions.self, from: data)
        )
    }

    func search(_ query: String) async throws -> PhoenixPage {
        // The server refuses punctuation and encoded spaces, words are joined by a plus
        let words = query
            .split { !$0.isLetter && !$0.isNumber }
            .compactMap { $0.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) }
        if words.isEmpty {
            return PhoenixPage(meta: nil, content: nil)
        }
        return try await page("/response/template/suche_select_json/term/\(words.joined(separator: "+"))/sort/online")
    }
}

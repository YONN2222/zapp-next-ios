import Foundation
import OSLog

nonisolated let arteLogger = Logger(subsystem: "com.yonn2222.Zapp", category: "ArteSource")

/// The requests to ARTE. No key or login is needed.
nonisolated struct ArteAPI: Sendable {
    private static let catalogUrl = "https://api.arte.tv/api/emac/v4/de/web"
    private static let playerUrl = "https://api.arte.tv/api/player/v2/config/de"

    let client: HTTPClient

    func page(_ page: CatalogPage) async throws -> ArtePage {
        let code = switch page {
        // Without a page for children, only the rows for them stay
        case .home, .kids: "HOME"
        case .series: "SER"
        case .films: "CIN"
        case .documentaries: "DOR"
        }
        return try await client.decoded(from: "\(Self.catalogUrl)/pages/\(code)/")
    }

    func collection(_ id: String) async throws -> ArtePage {
        try await client.decoded(from: "\(Self.catalogUrl)/collections/\(id)/")
    }

    func program(_ id: String) async throws -> ArtePage {
        try await client.decoded(from: "\(Self.catalogUrl)/programs/\(id)/")
    }

    /// A following page of a zone. The address comes from the previous page.
    func content(at url: String) async throws -> ArteContent {
        try await client.decoded(from: url)
    }

    func playerConfig(_ programId: String) async throws -> ArtePlayerConfig {
        try await client.decoded(from: "\(Self.playerUrl)/\(programId)")
    }

    func search(_ query: String) async throws -> ArtePage {
        let address = URL(string: "\(Self.catalogUrl)/pages/SEARCH/")?.setting(["page": "1", "query": query])
        return try await client.decoded(from: address?.absoluteString ?? "")
    }
}

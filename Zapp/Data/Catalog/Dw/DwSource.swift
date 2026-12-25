import Foundation

/// DW has one list of all German videos, newest first. No key or login is needed.
nonisolated struct DwSource: CatalogSource {
    private static let baseUrl = "https://api.dw.com/api"
    /// DW has no category for documentaries, so the long videos count as such.
    private static let documentarySeconds = 20 * 60

    private let client: HTTPClient

    var broadcaster: Broadcaster { .dw }

    init(client: HTTPClient = .live) {
        self.client = client
    }

    func loadPage(_ page: CatalogPage) async throws -> [CatalogRow] {
        switch page {
        case .home:
            return CatalogRow.short(id: "latest", title: "Neu bei DW", items: try await videos(onPage: 1))
        case .documentaries:
            let long = try await recentVideos().filter { ($0.durationSeconds ?? 0) >= Self.documentarySeconds }
            return CatalogRow.short(id: "documentaries", title: "Reportagen von DW", items: long)
        case .series, .films, .kids:
            return []
        }
    }

    func loadSeries(_ item: CatalogItem) async throws -> SeriesDetails {
        throw DwError.noSeries
    }

    func loadVideo(_ item: CatalogItem) async throws -> MediathekShow {
        let detail: DwDetail = try await client.decoded(from: "\(Self.baseUrl)/detail/video/\(item.id)")
        return try DwMapping.show(from: detail, item: item)
    }

    // The API has no search, so only the newest three pages are searched
    func search(_ query: String) async throws -> [CatalogItem] {
        try await recentVideos().filter { item in
            item.title.localizedStandardContains(query)
                || item.description?.localizedStandardContains(query) == true
        }
    }

    private func recentVideos() async throws -> [CatalogItem] {
        async let first = videos(onPage: 1)
        async let second = videos(onPage: 2)
        async let third = videos(onPage: 3)
        return try await first + second + third
    }

    private func videos(onPage page: Int) async throws -> [CatalogItem] {
        let list: DwList = try await client.decoded(from: "\(Self.baseUrl)/list/mediacenter/1?pageIndex=\(page)")
        return list.items.elements.compactMap { DwMapping.item(from: $0) }
    }
}

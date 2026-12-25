import Foundation

nonisolated struct SrfSource: CatalogSource {
    private static let seriesTopicId = "fa793c13-bebc-41b9-9710-bf8a34192c15"
    private static let documentaryTopicId = "516421f0-ec89-43ba-823b-1b5ceec262f3"
    /// SRF shows its films as the episodes of one show.
    private static let filmShowId = "c5f011e6-e1d0-0001-94b7-cb557740172f"

    private let api: SrfAPI

    var broadcaster: Broadcaster { .srf }

    init(client: HTTPClient = .live) {
        api = SrfAPI(client: client)
    }

    func loadPage(_ page: CatalogPage) async throws -> [CatalogRow] {
        switch page {
        case .home:
            return try await homeRows()
        case .series:
            let items = SrfCatalogMapping.items(from: try await api.shows(), topicId: Self.seriesTopicId)
            return CatalogRow.short(id: "series", title: "Serien von SRF", items: items)
        case .films:
            let composition = try await api.episodes(ofShow: Self.filmShowId, pageSize: 40)
            let items = composition.episodeList.elements
                .flatMap { $0.mediaList.elements }
                .compactMap { SrfCatalogMapping.item(from: $0) }
            return CatalogRow.short(id: "films", title: "Filme von SRF", items: items)
        case .documentaries:
            let items = SrfCatalogMapping.items(from: try await api.shows(), topicId: Self.documentaryTopicId)
            return CatalogRow.short(id: "documentaries", title: "Dokus und Reportagen von SRF", items: items)
        case .kids:
            return []
        }
    }

    func loadSeries(_ item: CatalogItem) async throws -> SeriesDetails {
        let composition = try await api.episodes(ofShow: item.id, pageSize: 100)
        var series = item
        series.description = composition.show?.lead ?? item.description
        let season = Season(title: item.title, page: SrfCatalogMapping.episodePage(from: composition))
        return SeriesDetails(item: series, seasons: [season])
    }

    func loadEpisodes(of item: CatalogItem, page: String) async throws -> EpisodePage {
        SrfCatalogMapping.episodePage(from: try await api.episodes(at: page))
    }

    func loadVideo(_ item: CatalogItem) async throws -> MediathekShow {
        let composition = try await api.mediaComposition(videoId: item.id)
        return try SrfVideoMapping.show(from: composition, item: item)
    }

    func search(_ query: String) async throws -> [CatalogItem] {
        let result = try await api.searchShows(query)
        return result.searchResultShowList.elements.compactMap { SrfCatalogMapping.item(from: $0) }
    }

    private func homeRows() async throws -> [CatalogRow] {
        async let trending = api.mediaList("trending")
        async let latest = api.mediaList("latestEpisodes")

        let trendingItems = SrfCatalogMapping.itemsWithSeries(from: try await trending.mediaList.elements)
        let latestItems = SrfCatalogMapping.itemsWithSeries(from: try await latest.mediaList.elements)

        return CatalogRow.short(id: "trending", title: "Beliebt bei SRF", items: trendingItems)
            + CatalogRow.short(id: "latest", title: "Neu bei SRF", items: latestItems)
    }
}

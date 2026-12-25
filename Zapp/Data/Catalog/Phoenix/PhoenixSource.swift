import Foundation

/// phoenix, read from the public JSON of its website. It has documentaries but no other categories.
nonisolated struct PhoenixSource: CatalogSource {
    private static let documentariesId = "121583"

    private let api: PhoenixAPI

    var broadcaster: Broadcaster { .phoenix }

    init(client: HTTPClient = .live) {
        api = PhoenixAPI(client: client)
    }

    func loadPage(_ page: CatalogPage) async throws -> [CatalogRow] {
        guard page == .home || page == .documentaries else { return [] }

        let documentaries = try await api.page("/response/id/\(Self.documentariesId)")
        let overview = try await api.page("/response/template/sendungseite_overview_json")

        var shows = overview.teasers.filter { PhoenixCatalogMapping.showId($0) != Self.documentariesId }
        if page == .documentaries {
            shows = shows.filter { $0.typ == "Dokumentationen" }
        }

        return CatalogRow.short(
            id: "documentaries",
            title: "Dokumentationen bei phoenix",
            items: documentaries.teasers.compactMap(PhoenixCatalogMapping.videoItem)
        ) + CatalogRow.short(
            id: "shows",
            title: page == .home ? "Sendungen bei phoenix" : "Doku-Reihen bei phoenix",
            items: shows.compactMap(PhoenixCatalogMapping.showItem)
        )
    }

    func loadSeries(_ item: CatalogItem) async throws -> SeriesDetails {
        let page = try await api.page("/response/id/\(item.id)")
        var series = item
        series.description = PhoenixCatalogMapping.filled(page.meta?.description) ?? item.description
        let season = Season(title: item.title, page: PhoenixCatalogMapping.episodePage(from: page))
        return SeriesDetails(item: series, seasons: [season])
    }

    func loadEpisodes(of item: CatalogItem, page: String) async throws -> EpisodePage {
        PhoenixCatalogMapping.episodePage(from: try await api.page(page))
    }

    func loadVideo(_ item: CatalogItem) async throws -> MediathekShow {
        let videoId = try await api.article(item.id).videoId()
        let details = try await api.videoDetails(videoId)
        let streams = try await api.streams(of: details)
        try PhoenixVideoMapping.checkAge(streams.restrictions, now: Date())

        let show = try PhoenixVideoMapping.show(videoId: videoId, details: details, streams: streams.ptmd)
        if streams.ptmd.isLimitedToCountries {
            try await api.client.checkRegion(ofStream: show.adaptiveUrl)
        }
        return show
    }

    func search(_ query: String) async throws -> [CatalogItem] {
        try await api.search(query).teasers.compactMap(PhoenixCatalogMapping.videoItem)
    }
}

import Foundation

nonisolated struct ArteSource: CatalogSource {
    private let api: ArteAPI

    var broadcaster: Broadcaster { .arte }

    init(client: HTTPClient = .live) {
        api = ArteAPI(client: client)
    }

    func loadPage(_ page: CatalogPage) async throws -> [CatalogRow] {
        ArteCatalogMapping.rows(from: try await api.page(page))
    }

    func loadRowPage(_ page: String) async throws -> CatalogItemPage {
        ArteCatalogMapping.itemPage(from: try await api.content(at: page), withPortrait: true)
    }

    func loadSeries(_ item: CatalogItem) async throws -> SeriesDetails {
        let collection = try await api.collection(item.id)
        let header = ArteSeriesMapping.header(of: collection)

        let seasons = ArteSeriesMapping.seasonZones(of: collection).map { zone in
            let title = ArteSeriesMapping.isSeason(zone) ? zone.title : header?.title
            return Season(title: title ?? item.title, page: ArteSeriesMapping.episodePage(from: zone.content))
        }

        var series = item
        // A series that was only found through one of its episodes
        if series.title.isEmpty, let title = header?.title { series.title = title }
        series.description = header?.shortDescription ?? item.description
        return SeriesDetails(item: series, seasons: seasons)
    }

    func loadEpisodes(of item: CatalogItem, page: String) async throws -> EpisodePage {
        ArteSeriesMapping.episodePage(from: try await api.content(at: page))
    }

    func loadVideo(_ item: CatalogItem) async throws -> MediathekShow {
        let config = try await api.playerConfig(item.id)
        return try ArteMediaSelection.show(item, config: config, now: Date())
    }

    /// "Auch interessant für Sie" of a video, "Zum selben Thema" of a series.
    func loadRecommendations(for item: CatalogItem) async throws -> [CatalogItem] {
        let isSeries = item.kind == .series
        let page = try await isSeries ? api.collection(item.id) : api.program(item.id)
        let code = isSeries ? "collection_associated_" : "program_recommendations_"
        return page.zones.elements
            .filter { $0.code?.hasPrefix(code) == true }
            .flatMap { $0.content?.data?.elements ?? [] }
            .compactMap { ArteCatalogMapping.item(from: $0, withPortrait: false) }
    }

    func search(_ query: String) async throws -> [CatalogItem] {
        let page = try await api.search(query)
        return page.zones.elements
            .flatMap { $0.content?.data?.elements ?? [] }
            .compactMap { ArteCatalogMapping.item(from: $0, withPortrait: false) }
    }
}

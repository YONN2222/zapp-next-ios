import Foundation
import OSLog

/// ARD Mediathek, see https://www.ardmediathek.de
nonisolated struct ArdSource: CatalogSource {
    let broadcaster = Broadcaster.ard
    private let client: HTTPClient

    init(client: HTTPClient = .live) {
        self.client = client
    }

    func loadPage(_ page: CatalogPage) async throws -> [CatalogRow] {
        try await loadRows(page) { _ in true }
    }

    /// Every row is a request of its own.
    func loadHome(_ groups: Set<String>) async throws -> [CatalogRow] {
        try await loadRows(.home) { widget in
            groups.contains(RowGroups.shared.group(ofTitle: widget.title ?? "", id: widget.id ?? "") ?? RowGroups.topicsKey)
        }
    }

    private func loadRows(_ page: CatalogPage, isWanted: (ArdWidget) -> Bool) async throws -> [CatalogRow] {
        let answer = try await load(ArdPage.self, from: ArdRequests.pageURL(page))
        let widgets = ArdItemMapping.rowWidgets(answer)
        let stages = widgets.filter { $0.type == "stage" }
        let rows = RowGroups.shared.choose(from: widgets.filter { $0.type != "stage" }, page: page) { $0.title ?? "" } id: { $0.id ?? "" }
        return try await loadEach(stages + rows.filter(isWanted), load: loadRow).filter { !$0.items.isEmpty }
    }

    func loadRowPage(_ page: String) async throws -> CatalogItemPage {
        guard let address = ArdRequests.trustedURL(page) else { throw ArdError.missingAddress }
        let answer = try await load(ArdWidget.self, from: address)
        return CatalogItemPage(
            items: ArdItemMapping.items(answer.teasers?.elements ?? []),
            nextPage: try ArdSeasonMapping.nextPage(after: answer.pagination, of: address)
        )
    }

    func loadSeries(_ item: CatalogItem) async throws -> SeriesDetails {
        let series = try await load(ArdPage.self, from: ArdRequests.seriesURL(item))

        let seasons = try ArdSeasonMapping.seasonWidgets(series).map { widget in
            let number = ArdSeasonMapping.seasonNumber(widget)
            let address = ArdRequests.trustedURL(widget.links?.selfLink?.href)
            let page = EpisodePage(
                episodes: ArdSeasonMapping.episodes(widget.teasers?.elements ?? []),
                nextPage: try ArdSeasonMapping.nextPage(after: widget.pagination, of: address)
            )
            return Season(title: widget.title ?? number.map { "Staffel \($0)" } ?? item.title, page: page)
        }

        var detailedItem = item
        detailedItem.description = series.synopsis ?? item.description
        detailedItem.channel = series.publicationService?.name.map(ArdItemMapping.channel) ?? item.channel
        detailedItem.landscapeImageUrl = ArdItemMapping.landscapeImageURL(series.image) ?? item.landscapeImageUrl

        return SeriesDetails(item: detailedItem, seasons: seasons)
    }

    func loadEpisodes(of item: CatalogItem, page: String) async throws -> EpisodePage {
        guard let address = ArdRequests.trustedURL(page) else { throw ArdError.missingAddress }
        let answer = try await load(ArdWidget.self, from: address)
        return EpisodePage(
            episodes: ArdSeasonMapping.episodes(answer.teasers?.elements ?? []),
            nextPage: try ArdSeasonMapping.nextPage(after: answer.pagination, of: address)
        )
    }

    func loadVideo(_ item: CatalogItem) async throws -> MediathekShow {
        let answer = try await load(ArdPage.self, from: ArdRequests.videoURL(item))
        return try ArdVideoMapping.show(from: answer, item: item)
    }

    /// Series first, then videos.
    func search(_ query: String) async throws -> [CatalogItem] {
        async let series = teasers(at: ArdRequests.searchURL("grouping", query: query))
        async let videos = teasers(at: ArdRequests.searchURL("vod", query: query))
        async let titles = titleTeasers(query)
        return ArdItemMapping.items(try await series + titles + videos)
    }

    private func teasers(at url: URL) async throws -> [ArdTeaser] {
        try await load(ArdWidget.self, from: url).teasers?.elements ?? []
    }

    /// Only adds to the other results, so they stay without it.
    private func titleTeasers(_ query: String) async -> [ArdTeaser] {
        do {
            return try await teasers(at: ArdRequests.titleSearchURL(query))
        } catch {
            Logger(subsystem: "com.yonn2222.Zapp", category: "ArdSource").error("No search by title: \(String(describing: error))")
            return []
        }
    }

    private func loadRow(_ widget: ArdWidget) async throws -> CatalogRow {
        let page = try await loadRowPage(ArdRequests.rowURL(widget).absoluteString)
        return CatalogRow(id: widget.id ?? "", title: widget.title ?? "", isStage: widget.type == "stage", page: page, source: .ard)
    }

    private func load<Answer: Decodable & Sendable>(_ type: Answer.Type, from url: URL) async throws -> Answer {
        try await client.decoded(from: url.absoluteString)
    }
}

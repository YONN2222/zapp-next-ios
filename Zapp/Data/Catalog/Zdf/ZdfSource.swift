import Foundation
import OSLog

/// ZDF including ZDFneo, ZDFinfo, 3sat and KiKA.
nonisolated struct ZdfSource: CatalogSource {
    let broadcaster = Broadcaster.zdf

    private let client: HTTPClient
    private let api: ZdfApi

    init(client: HTTPClient = .live) {
        self.client = client
        api = ZdfApi(client: client)
    }

    func loadPage(_ page: CatalogPage) async throws -> [CatalogRow] {
        switch page {
        case .home: try await loadHome(try await api.homeCanonical(), page: page)
        case .series: try await loadCategory("pub-form-10010")
        case .films: try await loadCategory("pub-form-10004")
        case .documentaries: try await loadCategory("pub-form-10003")
        case .kids: try await loadHome("curated-collection-zdftivi-startseite-100", page: page)
        }
    }

    func loadSeries(_ item: CatalogItem) async throws -> SeriesDetails {
        let firstPage = try await loadEpisodePage(item.id, seasonIndex: 0, after: nil)
        guard let seasonList = firstPage.seasonList?.nodes else {
            throw ZdfError("ZDF series has no seasons.")
        }

        let seasons = try seasonList.enumerated().map { index, season in
            let title = season.title ?? "Staffel \(season.number ?? index + 1)"
            if index == 0 {
                return Season(title: title, page: try episodePage(firstPage, seasonIndex: 0))
            }
            return Season(title: title, firstPage: "\(index)|")
        }

        var seriesItem = item
        seriesItem.description = firstPage.teaser?.description ?? item.description
        // ZDF lists the newest season first
        return SeriesDetails(item: seriesItem, seasons: seasons.reversed())
    }

    /// Pages are named by the position of the season and the cursor of the last answer.
    func loadEpisodes(of item: CatalogItem, page: String) async throws -> EpisodePage {
        let parts = page.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2, let seasonIndex = Int(parts[0]) else {
            throw ZdfError("Unknown page of a ZDF series.")
        }
        let cursor = parts[1].isEmpty ? nil : String(parts[1])
        let answer = try await loadEpisodePage(item.id, seasonIndex: seasonIndex, after: cursor)
        return try episodePage(answer, seasonIndex: seasonIndex)
    }

    private func episodePage(_ answer: ZdfSeries, seasonIndex: Int) throws -> EpisodePage {
        guard let episodes = answer.seasons?.nodes?.elements.first?.episodes else {
            throw ZdfError("ZDF season has no episodes.")
        }
        let cursor = episodes.pageInfo?.hasNextPage == true ? episodes.pageInfo?.endCursor : nil
        return EpisodePage(
            episodes: ZdfTeaserMapping.episodes(episodes.nodes?.elements ?? []),
            nextPage: cursor.map { "\(seasonIndex)|\($0)" }
        )
    }

    /// The picture of what ZDF shows right now.
    func livePictureUrl() async -> URL? {
        let video = try? await api.query(ZdfQueries.video, as: ZdfVideo.self) { _ in ["canonical": "zdf-live-beitrag-100"] }
        return video.flatMap(ZdfTeaserMapping.videoItem)?.landscapeImageUrl
    }

    func loadVideo(_ item: CatalogItem) async throws -> MediathekShow {
        let video = try await api.query(ZdfQueries.video, as: ZdfVideo.self) { _ in
            ["canonical": item.id]
        }
        try ZdfVideoMapping.checkAge(video)

        guard let ptmdTemplate = ZdfTeaserMapping.mainMedia(video)?.ptmdTemplate else {
            throw ZdfError("ZDF video has no stream.")
        }
        async let signLanguage = signLanguageStreams(video)
        let streams = try await api.streams(ptmdTemplate: ptmdTemplate)
        let show = try ZdfVideoMapping.show(video, streams: streams, signLanguage: await signLanguage)

        if streams.isLimitedToCountries {
            try await client.checkRegion(ofStream: show.adaptiveUrl)
        }
        return show
    }

    /// The video also plays without it, so errors only mean that it can not be chosen.
    private func signLanguageStreams(_ video: ZdfVideo) async -> ZdfPtmd? {
        let media = video.currentMedia?.nodes?.elements.first { $0.vodMediaType == "DGS" }
        guard let template = media?.ptmdTemplate else { return nil }
        do {
            return try await api.streams(ptmdTemplate: template)
        } catch {
            zdfLog.error("No sign language: \(String(describing: error))")
            return nil
        }
    }

    func search(_ query: String) async throws -> [CatalogItem] {
        let search = try await api.query(ZdfQueries.search, as: ZdfSearch.self) { _ in
            ["query": query, "first": 24]
        }
        let teasers = (search.results?.elements ?? []).compactMap(\.item)

        // Other sources deliver the content of ARD and ARTE
        return ZdfTeaserMapping.items(teasers.filter { teaser in
            let owner = (teaser.fields.contentOwner?.title ?? "").uppercased()
            return !owner.hasPrefix("ARD") && !owner.hasPrefix("ARTE")
        })
    }

    /// The start page of ZDF or of its children's programme.
    private func loadHome(_ canonical: String, page: CatalogPage) async throws -> [CatalogRow] {
        // ZDF refuses more than 26 items
        let home = try await api.query(ZdfQueries.home, as: ZdfHome.self) { _ in
            ["canonical": canonical, "rows": 30, "teasers": 26]
        }

        let rows = (home.modules?.nodes?.elements ?? []).compactMap { module -> CatalogRow? in
            guard module.__typename == "StaticHorizontalCluster", let id = module.id, let title = module.title else {
                return nil
            }
            var items = ZdfTeaserMapping.items(module.items?.nodes?.elements ?? [])
            // ZDF does not mark single teasers
            if page == .kids {
                for index in items.indices { items[index].isForKids = true }
            }
            return items.isEmpty ? nil : CatalogRow(id: id, title: title, items: items)
        }
        return RowGroups.shared.choose(from: rows, page: page, title: \.title, id: \.id)
    }

    /// Pages are named by the category, its tab and the cursor of the last answer.
    func loadRowPage(_ page: String) async throws -> CatalogItemPage {
        let parts = page.split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 3 else { throw ZdfError("Unknown page of a ZDF row.") }
        let content = try await loadTab(parts[0], tabId: parts[1], after: parts[2].isEmpty ? nil : parts[2])
        let cursor = content.pageInfo?.hasNextPage == true ? content.pageInfo?.endCursor : nil
        return CatalogItemPage(
            items: ZdfTeaserMapping.items(content.smartCollections?.elements ?? []),
            nextPage: cursor.map { "\(parts[0])|\(parts[1])|\($0)" }
        )
    }

    /// One row per tab of the category page.
    private func loadCategory(_ collectionId: String) async throws -> [CatalogRow] {
        let overview = try await loadTab(collectionId, tabId: nil)
        let tabs = RowGroups.shared.choose(from: overview.tabs?.elements ?? [], title: \.label, id: \.id)

        return try await loadEach(tabs) { tab in
            let page = try await loadRowPage("\(collectionId)|\(tab.id)|")
            return CatalogRow(id: tab.id, title: tab.label, page: page, source: .zdf)
        }
    }

    private func loadTab(_ collectionId: String, tabId: String?, after: String? = nil) async throws -> ZdfCategory {
        try await api.query(ZdfQueries.category, as: ZdfCategory.self) { session in
            var input: [String: Any] = [
                "appId": session.webAppId,
                "pagination": after.map { ["first": 24, "after": $0] } ?? ["first": 24],
                "user": ["abGroup": "gruppe-a", "userSegment": "segment_0"]
            ]
            if let tabId {
                input["tabId"] = tabId
            }
            return ["collectionId": collectionId, "input": input]
        }
    }

    private func loadEpisodePage(_ canonical: String, seasonIndex: Int, after: String?) async throws -> ZdfSeries {
        try await api.query(ZdfQueries.series, as: ZdfSeries.self) { _ in
            var variables: [String: Any] = ["canonical": canonical, "seasonIndex": seasonIndex, "first": 100]
            if let after {
                variables["after"] = after
            }
            return variables
        }
    }
}

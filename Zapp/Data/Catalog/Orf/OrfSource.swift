import Foundation

nonisolated enum OrfError: Error, Equatable {
    case noPageData
    case noVideo
    case noSeries
    case noStream
}

/// ORF ON, read from its public web pages. The login data embedded in them is never read.
nonisolated struct OrfSource: CatalogSource {
    private static let baseUrl = "https://on.orf.at"

    private let client: HTTPClient
    private let country: @Sendable () async -> String?

    var broadcaster: Broadcaster { .orf }

    init(
        client: HTTPClient = .live,
        country: @escaping @Sendable () async -> String? = { await GeoRestrictionService.shared.currentCountryCode() }
    ) {
        self.client = client
        self.country = country
    }

    func loadPage(_ page: CatalogPage) async throws -> [CatalogRow] {
        switch page {
        case .home:
            let country = await country()
            return try OrfCatalogMapping.homeRows(from: try await pageData("")).map { row in
                var row = row
                row.items = playable(row.items, in: country)
                return row
            }
        case .series:
            return try await categoryRows("13776494", id: "series", title: "Serien bei ORF")
        case .films:
            return try await categoryRows("2703833", id: "films", title: "Filme bei ORF")
        case .documentaries:
            return try await categoryRows("1173", id: "documentaries", title: "Reportagen und Dokus bei ORF")
        case .kids:
            return []
        }
    }

    func loadSeries(_ item: CatalogItem) async throws -> SeriesDetails {
        try OrfCatalogMapping.series(item, from: try await pageData("sendereihe/\(item.id)"), country: await country())
    }

    func loadVideo(_ item: CatalogItem) async throws -> MediathekShow {
        let video = try OrfVideoMapping.video(from: try await pageData("video/\(item.id)"))
        let show = try OrfVideoMapping.show(video)

        if video.right == "austria" {
            try await checkRegion(of: show)
        }
        return show
    }

    func search(_ query: String) async throws -> [CatalogItem] {
        let items = try OrfSearch.items(from: try await client.load(try OrfSearch.request(query)))
        return playable(items, in: await country())
    }

    /// Most new films of ORF only play in Austria. Elsewhere nobody should have to try them one by one.
    private func playable(_ items: [CatalogItem], in country: String?) -> [CatalogItem] {
        items.filter { $0.countryLimit?.blocks(country) != true }
    }

    private func categoryRows(_ category: String, id: String, title: String) async throws -> [CatalogRow] {
        let data = try await pageData("kategorie/\(category)")
        return try OrfCatalogMapping.categoryRows(from: data, id: id, title: title)
    }

    private func pageData(_ path: String) async throws -> OrfPageData {
        guard let url = URL(string: "\(Self.baseUrl)/\(path)") else {
            throw URLError(.badURL)
        }
        return try OrfPageData(html: await client.get(url))
    }

    /// Outside of Austria the server answers with a placeholder clip instead of an error.
    /// Its playlist is the only one without a resolution.
    private func checkRegion(of show: MediathekShow) async throws {
        guard let url = show.adaptiveUrl else {
            throw OrfError.noStream
        }
        let playlist = String(decoding: try await client.get(url), as: UTF8.self)
        if !playlist.contains("RESOLUTION=") {
            throw VideoBlockedError.region
        }
    }
}

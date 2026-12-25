import Foundation

nonisolated enum CatalogPage: String, Sendable {
    case home, series, films, documentaries
    /// Takes the place of all others in a kids profile.
    case kids
}

/// The catalog of one broadcaster. Every function may throw: `CatalogRepository` takes care of
/// errors, time limits, order and caching.
nonisolated protocol CatalogSource: Sendable {
    var broadcaster: Broadcaster { get }

    /// Returns no rows if the broadcaster has nothing for this page.
    func loadPage(_ page: CatalogPage) async throws -> [CatalogRow]
    /// The start page, if it is enough to load the rows of these groups. More rows do no harm.
    func loadHome(_ groups: Set<String>) async throws -> [CatalogRow]
    /// `page` comes from a row of this source.
    func loadRowPage(_ page: String) async throws -> CatalogItemPage
    /// All seasons, but only the episodes that come with the answer.
    func loadSeries(_ item: CatalogItem) async throws -> SeriesDetails
    /// `page` comes from a season of this source.
    func loadEpisodes(of item: CatalogItem, page: String) async throws -> EpisodePage
    /// Throws `VideoBlockedError` if the video exists but must not be played here or now.
    /// The repository sets the id and the image of the show.
    func loadVideo(_ item: CatalogItem) async throws -> MediathekShow
    func search(_ query: String) async throws -> [CatalogItem]
    /// Similar shows the broadcaster itself names, empty if it has none.
    func loadRecommendations(for item: CatalogItem) async throws -> [CatalogItem]
}

nonisolated extension CatalogSource {
    /// Most sources deliver the page with all rows in one answer.
    func loadHome(_ groups: Set<String>) async throws -> [CatalogRow] {
        try await loadPage(.home)
    }

    /// Most sources deliver complete rows.
    func loadRowPage(_ page: String) async throws -> CatalogItemPage {
        CatalogItemPage(items: [])
    }

    /// Some also deliver complete seasons.
    func loadEpisodes(of item: CatalogItem, page: String) async throws -> EpisodePage {
        EpisodePage(episodes: [])
    }

    func loadRecommendations(for item: CatalogItem) async throws -> [CatalogItem] { [] }
}

extension Broadcaster {
    var catalogSource: any CatalogSource {
        switch self {
        case .ard: ArdSource()
        case .zdf: ZdfSource()
        case .arte: ArteSource()
        case .srf: SrfSource()
        case .orf: OrfSource()
        case .phoenix: PhoenixSource()
        case .dw: DwSource()
        }
    }
}

// The parts of the ZDF answers that the app reads. Almost everything is optional because
// every query and every teaser type delivers a different set of fields.

nonisolated struct ZdfNodes<Element: Decodable & Sendable>: Decodable, Sendable {
    let nodes: LenientList<Element>?
}

nonisolated struct ZdfGraphQlResponse<Root: Decodable>: Decodable {
    /// Each query has exactly one root field.
    let data: [String: Root?]?
    let errors: [ZdfGraphQlError]?
}

nonisolated struct ZdfGraphQlError: Decodable, Sendable {
    let message: String?
}

nonisolated struct ZdfHome: Decodable, Sendable {
    let modules: ZdfNodes<ZdfModule>?
}

nonisolated struct ZdfModule: Decodable, Sendable {
    let __typename: String?
    let id: String?
    let title: String?
    let items: ZdfNodes<ZdfTeaser>?
}

nonisolated struct ZdfCategory: Decodable, Sendable {
    let tabs: LenientList<ZdfTab>?
    let smartCollections: LenientList<ZdfTeaser>?
    let pageInfo: ZdfPageInfo?
}

nonisolated struct ZdfTab: Decodable, Sendable {
    let id: String
    let label: String
}

nonisolated struct ZdfSearch: Decodable, Sendable {
    let results: LenientList<ZdfSearchResult>?
}

nonisolated struct ZdfSearchResult: Decodable, Sendable {
    let item: ZdfTeaser?
}

/// A video or a collection like a series or a film.
nonisolated struct ZdfTeaser: Decodable, Sendable {
    let typeName: String?
    /// The fields of the teaser itself. A collection only fills those it shares with a video.
    let fields: ZdfVideo
    /// Only for films.
    let video: ZdfVideo?
    /// Only for series.
    let countSeasons: Int?

    private nonisolated enum CodingKeys: String, CodingKey {
        case typeName = "__typename"
        case video, countSeasons
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        typeName = try container.decodeIfPresent(String.self, forKey: .typeName)
        video = try container.decodeIfPresent(ZdfVideo.self, forKey: .video)
        countSeasons = try container.decodeIfPresent(Int.self, forKey: .countSeasons)
        fields = try ZdfVideo(from: decoder)
    }
}

nonisolated struct ZdfVideo: Decodable, Sendable {
    let canonical: String?
    let title: String?
    let teaser: ZdfTeaserText?
    let contentOwner: ZdfTitle?
    let editorialDate: String?
    let contentType: String?
    let currentMediaType: String?
    let episodeInfo: ZdfEpisodeInfo?
    let smartCollection: ZdfTitle?
    let availability: ZdfAvailability?
    let currentMedia: ZdfNodes<ZdfMedia>?
    let sharingUrl: String?
}

nonisolated struct ZdfTitle: Decodable, Sendable {
    let title: String?
}

nonisolated struct ZdfTeaserText: Decodable, Sendable {
    let title: String?
    let description: String?
    let imageWithoutLogo: ZdfImage?
}

nonisolated struct ZdfImage: Decodable, Sendable {
    let layouts: ZdfImageLayouts?
}

nonisolated struct ZdfImageLayouts: Decodable, Sendable {
    let dim384X216: String?
    let dim768X432: String?
    let dim1280X720: String?
    let dim1920X1080: String?
}

nonisolated struct ZdfEpisodeInfo: Decodable, Sendable {
    let episodeNumber: Int?
}

nonisolated struct ZdfAvailability: Decodable, Sendable {
    let fskBlocked: Bool?
    let vod: ZdfVodAvailability?
}

nonisolated struct ZdfVodAvailability: Decodable, Sendable {
    let visibleTo: String?
    let fsk: String?
}

nonisolated struct ZdfMedia: Decodable, Sendable {
    let ptmdTemplate: String?
    let vodMediaType: String?
    let duration: Int?
    let tvService: String?
    let geoLocation: String?
}

nonisolated struct ZdfSeries: Decodable, Sendable {
    let teaser: ZdfTeaserText?
    /// Not a `LenientList`: the position of a season is what the query for its episodes asks for.
    let seasonList: ZdfSeasonList?
    let seasons: ZdfNodes<ZdfSeason>?
}

nonisolated struct ZdfSeasonList: Decodable, Sendable {
    let nodes: [ZdfSeason]
}

nonisolated struct ZdfSeason: Decodable, Sendable {
    let number: Int?
    let title: String?
    let episodes: ZdfEpisodes?
}

nonisolated struct ZdfEpisodes: Decodable, Sendable {
    let pageInfo: ZdfPageInfo?
    let nodes: LenientList<ZdfVideo>?
}

nonisolated struct ZdfPageInfo: Decodable, Sendable {
    let hasNextPage: Bool?
    let endCursor: String?
}

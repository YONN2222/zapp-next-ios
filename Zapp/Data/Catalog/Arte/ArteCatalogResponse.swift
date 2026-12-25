import Foundation

/// Answer of the page, collection and search requests.
nonisolated struct ArtePage: Decodable, Sendable {
    let zones: LenientList<ArteZone>
}

nonisolated struct ArteZone: Decodable, Sendable {
    let code: String?
    let title: String?
    let displayOptions: ArteDisplayOptions?
    let content: ArteContent?
}

nonisolated struct ArteDisplayOptions: Decodable, Sendable {
    let template: String?
}

/// Content of a zone, also the answer for the following pages of a zone.
nonisolated struct ArteContent: Decodable, Sendable {
    let data: LenientList<ArteTeaser>?
    let pagination: ArtePagination?
}

nonisolated struct ArtePagination: Decodable, Sendable {
    let links: ArteLinks?
}

nonisolated struct ArteLinks: Decodable, Sendable {
    let next: String?
}

nonisolated struct ArteTeaser: Decodable, Sendable {
    let programId: String?
    let kind: ArteKind?
    let title: String?
    let subtitle: String?
    let shortDescription: String?
    let mainImage: ArteImage?
    let duration: Int?
    let ageRating: Int?
    let availability: ArteAvailability?
    let episodeInfo: ArteEpisodeInfo?
    let geoblocking: ArteGeoblocking?
}

/// Countries that differ from the region of the code.
nonisolated struct ArteGeoblocking: Decodable, Sendable {
    let code: String?
    let inclusion: [String]?
    let exclusion: [String]?
}

nonisolated struct ArteKind: Decodable, Sendable {
    let code: String?
    let isCollection: Bool?
}

nonisolated struct ArteImage: Decodable, Sendable {
    /// Contains `__SIZE__` instead of the size.
    let url: String?
}

nonisolated struct ArteAvailability: Decodable, Sendable {
    let end: String?
}

nonisolated struct ArteEpisodeInfo: Decodable, Sendable {
    let episode: Int?
}

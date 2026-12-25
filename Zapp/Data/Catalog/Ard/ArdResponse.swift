import Foundation

// Parts of the ARD Mediathek answers that the app reads. Everything is optional because
// every kind of answer fills different fields.

/// Answer of a page, a series (grouping) or a single video (item).
nonisolated struct ArdPage: Decodable, Sendable {
    let widgets: LenientList<ArdWidget>?
    let synopsis: String?
    let image: ArdImage?
    let publicationService: ArdPublicationService?
    let fskRating: String?
}

/// Row of a page, season of a series or player of a video. Search answers have the same form.
nonisolated struct ArdWidget: Decodable, Sendable {
    let id: String?
    let type: String?
    let compilationType: String?
    let title: String?
    let teasers: LenientList<ArdTeaser>?
    let pagination: ArdPagination?
    let links: ArdLinks?

    // only filled for the player of a video
    let synopsis: String?
    let broadcastedOn: String?
    let blockedByFsk: Bool?
    let geoblocked: Bool?
    let maturityContentRating: String?
    let publicationService: ArdPublicationService?
    let show: ArdShow?
    let mediaCollection: ArdMediaCollection?
}

nonisolated struct ArdPagination: Decodable, Sendable {
    let pageNumber: Int?
    let pageSize: Int?
    let totalElements: Int?
}

nonisolated struct ArdTeaser: Decodable, Sendable {
    let type: String?
    let coreAssetType: String?
    let longTitle: String?
    let mediumTitle: String?
    let shortTitle: String?
    let duration: Int?
    let availableTo: String?
    let isChildContent: Bool?
    let maturityContentRating: String?
    let broadcastedOn: String?
    let images: ArdImages?
    let publicationService: ArdPublicationService?
    let show: ArdShow?
    let links: ArdLinks?
}

nonisolated struct ArdLinks: Decodable, Sendable {
    let selfLink: ArdLink?
    let target: ArdLink?

    enum CodingKeys: String, CodingKey {
        case selfLink = "self"
        case target
    }
}

nonisolated struct ArdLink: Decodable, Sendable {
    let id: String?
    let href: String?
}

nonisolated struct ArdImages: Decodable, Sendable {
    let aspect16x9: ArdImage?
    let aspect3x4: ArdImage?
}

nonisolated struct ArdImage: Decodable, Sendable {
    let src: String?
}

nonisolated struct ArdPublicationService: Decodable, Sendable {
    let name: String?
}

nonisolated struct ArdShow: Decodable, Sendable {
    let title: String?
}

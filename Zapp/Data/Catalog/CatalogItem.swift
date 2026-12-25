import Foundation

nonisolated enum CatalogItemKind: String, Codable, Sendable {
    case series, video, live
}

/// A series, a video or a live stream of one broadcaster, as shown on a card.
nonisolated struct CatalogItem: Codable, Hashable, Sendable {
    /// Only unique within its source.
    let id: String
    let source: Broadcaster
    let kind: CatalogItemKind
    var title: String
    var subtitle: String?
    var description: String?
    var channel: String?
    var landscapeImageUrl: URL?
    var portraitImageUrl: URL?
    var durationSeconds: Int?
    var seasonCount: Int?
    /// Address the source loads the details from, for sources where the id is not enough.
    var detailsUrl: URL?
    /// When the broadcaster removes the video, if it says so.
    var availableUntil: Date?
    /// Nil if it plays everywhere or the source does not say it in lists.
    var countryLimit: CountryLimit?
    /// The broadcaster says so, nil if it says nothing.
    var isForKids: Bool?
    var minimumAge: Int?
    /// Library id and season of the series, only for episodes.
    var seriesId: String?
    var seasonTitle: String?
    var episodeNumber: Int?

    /// The same item with the texts and images of the other one where it has none.
    /// A series that was only found through one of its episodes knows nothing but its id.
    func completed(by other: CatalogItem) -> CatalogItem {
        var item = self
        if item.title.isEmpty { item.title = other.title }
        item.subtitle = subtitle ?? other.subtitle
        item.description = description ?? other.description
        item.channel = channel ?? other.channel
        item.landscapeImageUrl = landscapeImageUrl ?? other.landscapeImageUrl
        item.portraitImageUrl = portraitImageUrl ?? other.portraitImageUrl
        item.detailsUrl = detailsUrl ?? other.detailsUrl
        item.availableUntil = availableUntil ?? other.availableUntil
        item.isForKids = isForKids ?? other.isForKids
        item.minimumAge = minimumAge ?? other.minimumAge
        return item
    }

    /// 12 for "FSK12" and "FSK 12", nil for "none".
    static func minimumAge(from rating: String?) -> Int? {
        rating.flatMap { Int($0.filter(\.isNumber)) }
    }

    /// Source and id of a library id, nil for shows that do not come from the catalog.
    static func parse(libraryId: String) -> (source: Broadcaster, id: String)? {
        guard let separator = libraryId.firstIndex(of: ":"),
              let source = Broadcaster(rawValue: String(libraryId[..<separator])) else { return nil }
        return (source, String(libraryId[libraryId.index(after: separator)...]))
    }

    /// Unique across all sources and stable, for example `ard:Y3JpZDovL`. The library stores this id.
    var libraryId: String {
        "\(source.rawValue):\(id)"
    }
}

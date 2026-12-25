import SwiftUI

/// Poster, or landscape image with title.
struct CatalogCard: View {
    let item: CatalogItem
    let isPoster: Bool
    /// How long the video is still there, in front of the other text because long ones are cut off.
    var showsExpiry = false

    private var subtitle: String {
        guard showsExpiry, let expiry = Expiry.text(until: item.availableUntil) else { return item.cardFacts }
        return expiry + ", " + item.cardFacts
    }

    var body: some View {
        Group {
            if isPoster {
                PosterCard(title: item.title, imageURL: item.coverUrl(isPoster: true), showsTitle: !item.hasTitleInPoster)
            } else {
                LandscapeCard(title: item.titleBesideSeries, subtitle: subtitle, imageURL: item.coverUrl(isPoster: false))
            }
        }
        .zoomSource(item.libraryId)
    }
}

extension CatalogItem {
    func coverUrl(isPoster: Bool) -> URL? {
        isPoster ? portraitImageUrl : landscapeImageUrl
    }

    /// Broadcasters print the title into their posters. Only those of 3sat in the ARD Mediathek are known to have none.
    var hasTitleInPoster: Bool {
        guard portraitImageUrl != nil else { return false }
        return source != .ard || ChannelTable.shared.find(name: channel ?? "")?.channel != "dreisat"
    }
}

extension CatalogRow {
    /// Posters have no line for the days that are left.
    var showsPosters: Bool { id != Self.expiringId && items.showsPosters }
}

extension [CatalogItem] {
    /// Mixed rows would be ragged, so a row only shows posters if every item has one.
    var showsPosters: Bool {
        allSatisfy { $0.portraitImageUrl != nil }
    }
}

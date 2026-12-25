import SwiftUI

/// A title of the list: from the catalog, or a video of the classic search.
struct SavedCard: View {
    @EnvironmentObject private var savedItems: SavedItemStore
    let title: SavedTitle
    let onNavigate: (CatalogRoute) -> Void
    /// Set on a card of a collection, where removing does not touch the list.
    var onRemove: (() -> Void)?
    /// Set if the collection is sorted by hand, with -1 or 1.
    var onMove: ((Int) -> Void)?

    var body: some View {
        Button {
            switch title.content {
            case .item(let item): onNavigate(.details(item))
            case .show(let show): onNavigate(.show(show))
            }
        } label: {
            switch title.content {
            case .item(let item):
                LandscapeCard(
                    title: item.titleBesideSeries,
                    subtitle: subtitle(item.facts, until: item.availableUntil),
                    imageURL: item.landscapeImageUrl ?? item.portraitImageUrl
                )
            case .show(let show):
                LandscapeCard(title: show.titleBesideSeries, subtitle: subtitle(show.topic, until: show.availableUntil)) {
                    ShowImage(show: PersistedMediathekShow(show: show))
                }
            }
        }
        .buttonStyle(.plain)
        .zoomSource(title.id)
        .contextMenu {
            if let onMove {
                Button("move_earlier") { onMove(-1) }
                Button("move_later") { onMove(1) }
            }
            Button(role: .destructive) {
                if let onRemove { onRemove() } else { savedItems.remove(title.id) }
            } label: {
                Label(onRemove == nil ? "remove_from_my_list" : "remove_from_collection", systemImage: "trash")
            }
        }
        .accessibilityIdentifier("saved-title")
    }

    /// The end comes first, because long texts are cut off.
    private func subtitle(_ text: String, until end: Date?) -> String {
        [Expiry.text(until: end), text].compactMap { $0 }.joined(separator: ", ")
    }
}

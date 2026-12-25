import SwiftUI

/// The parts of the own list.
enum LibrarySection: Hashable, CaseIterable {
    case continueWatching, saved, downloads

    var title: LocalizedStringResource {
        switch self {
        case .continueWatching: "continue_watching"
        case .saved: "remove_from_list"
        case .downloads: "personal_downloads"
        }
    }
}

/// The cards of one section, for its row and for its own page.
struct LibraryCards: View {
    @EnvironmentObject private var library: MediathekRepository
    @EnvironmentObject private var savedItems: SavedItemStore
    let section: LibrarySection
    /// Nil if the surrounding grid gives the width.
    var cardWidth: CGFloat?
    let onNavigate: (CatalogRoute) -> Void

    var body: some View {
        switch section {
        case .continueWatching:
            ForEach(library.continueWatching) { ContinueWatchingCard(show: $0).frame(width: cardWidth) }
        case .saved:
            ForEach(savedItems.titles) { title in
                SavedCard(title: title, onNavigate: onNavigate).frame(width: cardWidth)
            }
        case .downloads:
            ForEach(library.downloads) { DownloadCard(download: $0).frame(width: cardWidth) }
        }
    }
}

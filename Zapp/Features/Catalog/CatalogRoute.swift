import SwiftUI

/// Pages that every main destination can open.
enum CatalogRoute: Hashable {
    case category(CatalogPage)
    case allItems(CatalogRow)
    /// All of one genre, by the key of its group.
    case genre(String)
    case details(CatalogItem)
    case library(LibrarySection)
    case collection(ShowCollection.ID)
    /// The search of the classic mode, for everybody who does not use that mode.
    case wholeMediathek
    /// The shows of all channels for the next days.
    case program
    case history
    case statistics
    /// A show of the classic search, which has no page in the catalog.
    case show(MediathekShow)
}

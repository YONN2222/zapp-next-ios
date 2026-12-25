import Foundation

/// A row of the storage section that deletes something after asking.
struct DestructiveAction: Identifiable {
    let id: String
    let title: String
    let message: String
    /// How many there are to delete, nil if that is unknown. With 0 the row is off.
    var count: Int?
    let run: () async -> Void
}

extension DestructiveAction {
    static func all(
        library: MediathekRepository, savedItems: SavedItemStore, searches: SearchHistoryStore, history: HistoryStore
    ) -> [DestructiveAction] {
        var actions: [DestructiveAction] = []
        if BuildConfiguration.downloadsEnabled {
            actions.append(DestructiveAction(
                id: "downloads",
                title: String(localized: "settings_delete_downloads_title"),
                message: String(localized: "delete_downloads_message"),
                count: library.downloads.count,
                run: library.deleteAllDownloads
            ))
        }
        actions += [
            DestructiveAction(
                id: "cache",
                title: String(localized: "clear_cache"),
                message: String(localized: "clear_cache_message"),
                run: { try? await ContentCache.standard.clear() }
            ),
            DestructiveAction(
                id: "searches",
                title: String(localized: "delete_searches_title"),
                message: String(localized: "delete_searches_message"),
                count: searches.entries.count,
                run: searches.clear
            ),
            DestructiveAction(
                id: "saved",
                title: String(localized: "delete_saved_title"),
                message: String(localized: "delete_saved_message"),
                count: savedItems.titles.count,
                run: savedItems.removeAll
            ),
            DestructiveAction(
                id: "continue",
                title: String(localized: "delete_continue_title"),
                message: String(localized: "delete_continue_message"),
                count: library.continueWatching.count,
                run: library.deleteAllContinueWatching
            ),
            DestructiveAction(
                id: "history",
                title: String(localized: "delete_history_title"),
                message: String(localized: "delete_history_message"),
                count: history.entries.count,
                run: history.removeAll
            )
        ]
        return actions
    }
}

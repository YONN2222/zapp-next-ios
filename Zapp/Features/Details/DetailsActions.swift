import SwiftUI

/// Everything about a title besides playing and saving it, behind the three dots in the toolbar.
struct DetailsMenu: View {
    struct Watched {
        let title: LocalizedStringKey
        let symbol: String
        let action: () -> Void
    }

    @EnvironmentObject private var collections: CollectionStore
    @EnvironmentObject private var following: FollowStore
    @EnvironmentObject private var settings: AppSettings
    let title: () -> SavedTitle
    /// Nil for titles that never get new episodes.
    var series: CatalogItem?
    var watched: Watched?
    /// The page of the broadcaster.
    let address: URL?
    @State private var showsFollowHint = false
    @State private var isRefused = false

    var body: some View {
        Menu("more", systemImage: "ellipsis") {
            Button("add_to_collection", systemImage: "rectangle.stack.badge.plus") { collections.choose(for: title()) }
            if let series {
                Toggle("follow_series", systemImage: "bell", isOn: Binding(
                    get: { following.find(series) != nil },
                    set: { follows in if follows { follow(series) } else { unfollow(series) } }
                ))
                .accessibilityIdentifier("details-follow")
            }
            if let watched { Button(watched.title, systemImage: watched.symbol, action: watched.action) }
            // The page of the broadcaster leads everywhere
            if !settings.isKids, let address { ShareLink("share", item: address) }
        }
        .accessibilityIdentifier("details-more")
        .alert("follow_title", isPresented: $showsFollowHint) {
            if isRefused { Button("notifications_settings") { LocalNotifications.openSystemSettings() } }
            Button("ok", role: .cancel) {}
        } message: {
            Text(isRefused ? "notifications_off" : "follow_message")
        }
    }

    private func follow(_ series: CatalogItem) {
        let isFirst = following.series.isEmpty
        following.follow(series)
        Task {
            _ = await LocalNotifications.shared.isAllowed(asking: true)
            isRefused = await LocalNotifications.shared.isRefused()
            showsFollowHint = isFirst || isRefused
            await SeriesChecker.shared.check(series.libraryId, of: ProfileStore.shared.active)
        }
    }

    private func unfollow(_ series: CatalogItem) {
        guard let followed = following.find(series) else { return }
        following.unfollow(followed.id)
        LocalNotifications.shared.remove([
            PlannedNotification.identifier(.episodes, id: followed.id, profileId: ProfileStore.shared.active.id)
        ])
    }
}

/// Puts a title on the list or takes it off again. A long press offers the collections.
struct SaveButton: View {
    @EnvironmentObject private var collections: CollectionStore
    let isSaved: Bool
    let title: () -> SavedTitle
    let action: () -> Void

    var body: some View {
        Menu(isSaved ? "remove_from_list" : "add_to_list", systemImage: isSaved ? "checkmark" : "plus") {
            Button("add_to_collection", systemImage: "rectangle.stack.badge.plus") { collections.choose(for: title()) }
        } primaryAction: {
            action()
        }
        .menuStyle(.button)
        .sensoryFeedback(.impact, trigger: isSaved)
    }
}

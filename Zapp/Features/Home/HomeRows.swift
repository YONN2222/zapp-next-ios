import Combine
import SwiftUI

/// Started or saved titles. Nothing is there without any.
struct LibraryRow: View {
    @EnvironmentObject private var library: MediathekRepository
    @EnvironmentObject private var savedItems: SavedItemStore
    @Environment(\.cardSize) private var cardSize
    let section: LibrarySection
    let title: LocalizedStringResource
    let onNavigate: (CatalogRoute) -> Void

    private var count: Int {
        section == .continueWatching ? library.continueWatching.count : savedItems.titles.count
    }

    var body: some View {
        if count > 0 {
            CardRow(title: String(localized: title), onShowAll: count > 1 ? { onNavigate(.library(section)) } : nil) {
                LibraryCards(section: section, cardWidth: LandscapeCardSize.width * cardSize.scale, onNavigate: onNavigate)
            }
        }
    }
}

/// What the channels show right now.
struct LiveNowRow: View {
    @EnvironmentObject private var channels: ChannelRepository
    @EnvironmentObject private var guide: ProgramGuide
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var navigator: Navigator
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.cardSize) private var cardSize
    @State private var now = Date()
    private let clock = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    var body: some View {
        let shown = channels.shown(by: .all)
        let hasLivePage = !settings.bottomBar.hidden.contains(MainDestination.live.rawValue)
        if !shown.isEmpty {
            CardRow(title: String(localized: "live_now"), onShowAll: hasLivePage ? { navigator.select(.live) } : nil) {
                ForEach(shown) { channel in
                    LiveCard(channel: channel, now: now).frame(width: LandscapeCardSize.width * cardSize.scale)
                }
            }
            .onReceive(clock) { now = $0 }
            .task(id: scenePhase) { await guide.keepFresh(channels.ids, while: scenePhase == .active) }
        }
    }
}

/// A collection the user wants to see on home.
struct CollectionHomeRow: View {
    @EnvironmentObject private var collections: CollectionStore
    @Environment(\.cardSize) private var cardSize
    let collection: ShowCollection
    let onNavigate: (CatalogRoute) -> Void

    var body: some View {
        CardRow(title: collection.name, onShowAll: { onNavigate(.collection(collection.id)) }) {
            ForEach(collection.sortedShows) { title in
                SavedCard(title: title, onNavigate: onNavigate, onRemove: { collections.toggle(title, in: collection.id) })
                    .frame(width: LandscapeCardSize.width * cardSize.scale)
            }
        }
    }
}

/// Results of the classic search, they are not part of the catalog.
struct ShowsRow: View {
    @Environment(\.cardSize) private var cardSize
    let title: String
    let shows: [MediathekShow]
    let onNavigate: (CatalogRoute) -> Void

    var body: some View {
        CardRow(title: title) {
            ForEach(shows) { show in
                Button { onNavigate(.show(show)) } label: {
                    LandscapeCard(title: show.titleBesideSeries, subtitle: show.topic) { ShowImage(show: PersistedMediathekShow(show: show)) }
                }
                .buttonStyle(.plain)
                .frame(width: LandscapeCardSize.width * cardSize.scale)
            }
        }
    }
}

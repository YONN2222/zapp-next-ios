import Combine
import Foundation

/// The rows of home that are made for the profile: "Für dich", "Weil du ... geschaut hast" and "Bald nicht mehr verfügbar".
/// They are chosen once after the start and again after a show was finished, not while somebody looks at them.
@MainActor
final class PersonalRows: ObservableObject {
    /// Everything that makes a new choice necessary.
    private struct Reason: Equatable {
        let lastFinished: UUID?
        let remembersHistory: Bool
        let channelFilter: ChannelFilter
    }

    static let forYouId = "for_you"
    static let becauseId = "because_watched"

    /// Empty rows are left out. They belong in front of the other rows, before repeated shows are removed.
    @Published private(set) var rows: [CatalogRow] = []

    private let settings: AppSettings
    private let history: HistoryStore
    private let savedItems: SavedItemStore
    private let library: MediathekRepository
    private let collections: CollectionStore
    private var reason: Reason?

    init(
        settings: AppSettings, history: HistoryStore, savedItems: SavedItemStore, library: MediathekRepository,
        collections: CollectionStore
    ) {
        self.settings = settings
        self.history = history
        self.savedItems = savedItems
        self.library = library
        self.collections = collections
    }

    /// Call it whenever the rows of home are completely loaded. Most calls have nothing to do.
    func update(from loaded: [CatalogRow], catalog: CatalogRepository, now: Date = Date()) async {
        let reason = Reason(
            lastFinished: history.entries.first(where: \.isFinished)?.id,
            remembersHistory: settings.remembersHistory,
            channelFilter: settings.channelFilter
        )
        guard !loaded.isEmpty, reason != self.reason else { return }
        self.reason = reason

        var chosen: [CatalogRow] = []
        if settings.remembersHistory {
            let shows = userShows(rows: loaded)
            let known = ShowKeys(shows + startedShows)
            let candidates = await Self.withoutUnavailable(loaded, known: known, country: await country(for: loaded))
            let forYou = await Self.chooseForYou(candidates, shows: shows, now: now)
            chosen.append(row(Self.forYouId, forYou))
            if let because = await becauseRow(candidates, known: known.adding(forYou), catalog: catalog) { chosen.append(because) }
        }
        let saved = savedItems.items + collections.items
        chosen.append(row(CatalogRow.expiringId, Expiry.expiringSoon(saved: saved, started: library.startedShows, now: now)))
        // Meanwhile something was switched off, and a later call has chosen again
        guard reason == self.reason else { return }
        // The profile was changed or the page has gone, the next call does it again
        if Task.isCancelled {
            self.reason = nil
            return
        }
        rows = chosen.filter { !$0.items.isEmpty }
    }

    private func row(_ id: String, _ items: [CatalogItem]) -> CatalogRow {
        CatalogRow(id: id, title: CatalogRow.groupTitle(id), items: items)
    }

    /// The reason has to be true, so there is only a row for the show that was finished last.
    private func becauseRow(_ rows: [CatalogRow], known: ShowKeys, catalog: CatalogRepository) async -> CatalogRow? {
        guard let entry = history.entries.first(where: \.isFinished), let item = entry.shownItem else { return nil }
        let items = await catalog.similarShows(
            to: item, genre: entry.genre, rows: rows, leavingOut: known, minimum: SimilarShows.minimumOnHome
        )
        let title = String(localized: "because_watched \(item.title)")
        return CatalogRow(id: Self.becauseId, title: title, items: items)
    }

    private func userShows(rows: [CatalogRow]) -> [UserShow] {
        let saved = savedItems.titles.compactMap { title in
            title.item.map { item in
                UserShow(
                    showId: item.libraryId, title: item.title, kind: item.kind, group: RowGroups.genre(of: item, in: rows),
                    date: title.savedAt, watchedShare: nil
                )
            }
        }
        return history.entries.map(UserShow.init) + saved
    }

    /// They are in Weiterschauen or already seen. The history does not know those from before it was switched on.
    private var startedShows: [UserShow] {
        library.startedShows.map { UserShow(HistoryEntry(show: $0.show, start: $0.createdAt)) }
    }

    /// Only asked for if it makes a difference.
    private func country(for rows: [CatalogRow]) async -> String? {
        guard rows.contains(where: { $0.items.contains { $0.countryLimit != nil } }) else { return nil }
        return await GeoRestrictionService.shared.currentCountryCode()
    }

    @concurrent
    private nonisolated static func withoutUnavailable(
        _ rows: [CatalogRow], known: ShowKeys, country: String?
    ) async -> [CatalogRow] {
        rows.map { row in
            var row = row
            row.items = row.items.filter { !known.contains($0) && $0.countryLimit?.blocks(country) != true }
            return row
        }
    }

    @concurrent
    private nonisolated static func chooseForYou(_ rows: [CatalogRow], shows: [UserShow], now: Date) async -> [CatalogItem] {
        ForYou.choose(from: rows, shows: shows, now: now)
    }
}

nonisolated extension UserShow {
    /// One playing. Every episode counts for its series.
    init(_ entry: HistoryEntry) {
        let isSeries = entry.seriesKey != nil
        self.init(
            showId: entry.seriesId ?? entry.showId,
            title: entry.seriesTitle ?? entry.title,
            kind: isSeries ? .series : .video,
            group: entry.genre,
            date: entry.end,
            watchedShare: entry.share
        )
    }
}

private extension HistoryEntry {
    /// The series or film with its name. Nil for shows of the classic search, no source knows them.
    var shownItem: CatalogItem? {
        guard let video = show.catalogItem else { return nil }
        guard let seriesId, let (source, id) = CatalogItem.parse(libraryId: seriesId) else { return video }
        return CatalogItem(id: id, source: source, kind: .series, title: seriesTitle ?? title)
    }
}

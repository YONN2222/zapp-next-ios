import Combine
import Foundation

/// A series whose new episodes the user wants to hear of.
nonisolated struct FollowedSeries: Codable, Identifiable, Hashable, Sendable {
    /// New episodes whose notification waits for the morning.
    nonisolated struct Waiting: Codable, Hashable, Sendable {
        var count: Int
        let until: Date
    }

    let item: CatalogItem
    /// Library ids of the newest season. Nil until it was loaded for the first time.
    var knownIds: Set<String>?
    var checkedAt: Date?
    var waiting: Waiting?

    var id: String { item.libraryId }

    /// Remembers the list and returns what is new in it. The first list is only the starting point.
    mutating func update(with ids: [String], isNewestFirst: Bool) -> [String] {
        guard !ids.isEmpty else { return [] }
        let before = knownIds
        knownIds = Set(ids)
        guard let before else { return [] }
        // Only the first page of a long list is loaded. When one disappears, an old one moves up at its end.
        if isNewestFirst { return Array(ids.prefix { !before.contains($0) }) }
        return ids.filter { !before.contains($0) }
    }
}

/// The followed series of a profile, last one first.
@MainActor
final class FollowStore: ObservableObject {
    @Published private(set) var series: [FollowedSeries] {
        didSet {
            // The known episodes belong to this device
            changes.note(from: oldValue.map(\.item).keyed(by: \.libraryId), to: series.map(\.item).keyed(by: \.libraryId))
            storage.saveJSON(series, forKey: key)
        }
    }

    let changes: ListChanges
    private let storage: any ListStorage
    private let key = "followedSeries"

    init(storage: any ListStorage) {
        self.storage = storage
        changes = ListChanges(SyncList.followed, storage: storage)
        series = storage.loadJSON(forKey: key) ?? []
    }

    /// Also true if the same series is followed at another broadcaster.
    func find(_ item: CatalogItem) -> FollowedSeries? {
        series.first { $0.item.isSameShow(as: item) }
    }

    func follow(_ item: CatalogItem) {
        guard find(item) == nil else { return }
        series.insert(FollowedSeries(item: item), at: 0)
    }

    func unfollow(_ id: String) {
        series.removeAll { $0.id == id }
    }

    /// What other devices follow and do not follow any more. The episodes this device knows stay known.
    func bring(_ items: [CatalogItem], removing ids: Set<String>) {
        var changed = series.filter { !ids.contains($0.id) }
        for item in items {
            if let index = changed.firstIndex(where: { $0.id == item.libraryId }) {
                let old = changed[index]
                changed[index] = FollowedSeries(item: item, knownIds: old.knownIds, checkedAt: old.checkedAt, waiting: old.waiting)
            } else {
                changed.insert(FollowedSeries(item: item), at: 0)
            }
        }
        series = changed
    }

    /// Does nothing if the series is not followed any more.
    func save(_ changed: FollowedSeries) {
        guard let index = series.firstIndex(where: { $0.id == changed.id }) else { return }
        series[index] = changed
    }
}

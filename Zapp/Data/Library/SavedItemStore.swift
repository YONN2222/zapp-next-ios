import Combine
import Foundation

/// The list of the user: series and videos of the catalog, and videos of the classic search.
@MainActor
final class SavedItemStore: ObservableObject {
    static let key = "savedTitles"

    /// Last added first.
    @Published private(set) var titles: [SavedTitle] {
        didSet {
            changes.note(from: oldValue.keyed(by: \.id), to: titles.keyed(by: \.id))
            storage.saveJSON(titles, forKey: Self.key)
        }
    }

    let changes: ListChanges
    private let storage: any ListStorage

    init(storage: any ListStorage) {
        self.storage = storage
        changes = ListChanges(SyncList.saved, storage: storage)
        titles = storage.loadJSON(forKey: Self.key) ?? []
    }

    /// Without the videos of the classic search.
    var items: [CatalogItem] { titles.compactMap(\.item) }

    func contains(_ id: String) -> Bool {
        titles.contains { $0.id == id }
    }

    func contains(_ item: CatalogItem) -> Bool {
        contains(item.libraryId)
    }

    /// Adds the item or removes it if it is already on the list.
    func toggle(_ item: CatalogItem) {
        toggle(SavedTitle(item: item))
    }

    func toggle(_ show: MediathekShow) {
        toggle(SavedTitle(show: show))
    }

    func remove(_ id: String) {
        titles.removeAll { $0.id == id }
    }

    func removeAll() {
        titles = []
    }

    /// Adds titles that are not on the list yet, at its end.
    func add(_ others: [SavedTitle]) {
        var known = Set(titles.map(\.id))
        titles += others.filter { known.insert($0.id).inserted }
    }

    /// What other devices have saved and removed. All show the same order afterwards: by whole seconds, because the synced
    /// file only has those, then by id.
    func bring(_ others: [SavedTitle], removing ids: Set<String>) {
        let replaced = ids.union(others.map(\.id))
        titles = (titles.filter { !replaced.contains($0.id) } + others).sorted { first, second in
            (first.savedAt.timeIntervalSince1970.rounded(.down), first.id) > (second.savedAt.timeIntervalSince1970.rounded(.down), second.id)
        }
    }

    private func toggle(_ title: SavedTitle) {
        if contains(title.id) {
            remove(title.id)
        } else {
            titles.insert(title, at: 0)
        }
    }
}

import Combine
import Foundation

/// An own list of shows with a name. Also part of the backup file, so Android uses the same names.
nonisolated struct ShowCollection: Identifiable, Codable, Equatable, Sendable {
    nonisolated enum Order: String, Codable, CaseIterable, Sendable {
        case added, title, manual
    }

    var id = UUID()
    var name: String
    var createdAt = Date()
    var sortOrder = Order.added
    /// In the order the user has sorted them by hand, new ones first. `savedAt` is when a show was added.
    var shows: [SavedTitle] = []

    var sortedShows: [SavedTitle] {
        switch sortOrder {
        case .added: shows.sorted { $0.savedAt > $1.savedAt }
        case .title: shows.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case .manual: shows
        }
    }

    func contains(_ showId: String) -> Bool {
        shows.contains { $0.id == showId }
    }

    /// In the synced file, where the shows of all collections are one list.
    func entryId(of showId: String) -> String {
        "\(id.uuidString)/\(showId)"
    }

    /// The place of every show in the order by hand as a number, the lowest is first. A show keeps its number as long as
    /// the order allows it, so a move only changes what has moved.
    func positions(known: [String: Int]) -> [String: Int] {
        var positions: [String: Int] = [:]
        // New ones at the end come after all others
        let newAtTheEnd = shows.reversed().prefix { known[entryId(of: $0.id)] == nil }.count
        let highest = shows.compactMap { known[entryId(of: $0.id)] }.max() ?? -1
        var next = (position: highest + newAtTheEnd + 1, id: "")
        for show in shows.reversed() {
            let id = entryId(of: show.id)
            if let position = known[id], (position, id) < (next.position, next.id) {
                next = (position, id)
            } else {
                next = (next.position - 1, id)
            }
            positions[id] = next.position
        }
        return positions
    }
}

nonisolated extension ShowCollection {
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        sortOrder = try container.decode(Order.self, forKey: .sortOrder)
        shows = try container.decodeKnown([SavedTitle].self, forKey: .shows)
    }
}

/// The collections of one profile.
@MainActor
final class CollectionStore: ObservableObject {
    static let maximumCount = 50

    /// The oldest one first.
    @Published private(set) var collections: [ShowCollection] {
        didSet {
            noteChanges(since: oldValue)
            storage.saveJSON(collections, forKey: key)
            storage.saveJSON(positions, forKey: positionsKey)
        }
    }
    /// Of the shows of all collections, by their id in the synced file.
    private(set) var positions: [String: Int]
    /// The show for which the panel "Zu Sammlung hinzufügen" is open.
    @Published var isChoosing = false
    private(set) var chosenTitle: SavedTitle?

    let changes: ListChanges
    let showChanges: ListChanges
    private let storage: any ListStorage
    private let key = "collections"
    private let positionsKey = "collectionPositions"
    /// A collection can be a row on home, which has to follow its name.
    private let ownRows: OwnRowStore

    init(storage: any ListStorage, ownRows: OwnRowStore) {
        self.storage = storage
        self.ownRows = ownRows
        changes = ListChanges(SyncList.collections, storage: storage)
        showChanges = ListChanges(SyncList.collectionShows, storage: storage)
        let collections: [ShowCollection] = storage.loadJSON(forKey: key) ?? []
        self.collections = collections
        positions = Self.positions(of: collections, known: storage.loadJSON(forKey: positionsKey) ?? [:])
    }

    private static func positions(of collections: [ShowCollection], known: [String: Int]) -> [String: Int] {
        collections.reduce(into: [:]) { $0.merge($1.positions(known: known)) { $1 } }
    }

    var isFull: Bool { collections.count >= Self.maximumCount }

    /// Of all collections, a show can be in there more than once.
    var items: [CatalogItem] { collections.flatMap(\.shows).compactMap(\.item) }

    func collection(_ id: ShowCollection.ID) -> ShowCollection? {
        collections.first { $0.id == id }
    }

    func choose(for title: SavedTitle) {
        chosenTitle = title
        isChoosing = true
    }

    /// Nil without a name or if there are too many.
    @discardableResult
    func create(name: String) -> ShowCollection? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !isFull else { return nil }
        let collection = ShowCollection(name: name)
        collections.append(collection)
        return collection
    }

    func rename(_ id: ShowCollection.ID, to name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        change(id) { $0.name = name }
        if let row = ownRows.row(of: id) { ownRows.rename(row.id, to: name) }
    }

    /// The shows stay in the other collections.
    func delete(_ id: ShowCollection.ID) {
        collections.removeAll { $0.id == id }
        if let row = ownRows.row(of: id) { ownRows.delete(row.id) }
    }

    func sort(_ id: ShowCollection.ID, by order: ShowCollection.Order) {
        change(id) { $0.sortOrder = order }
    }

    /// Adds the show or removes it if it is already in there.
    func toggle(_ title: SavedTitle, in id: ShowCollection.ID) {
        change(id) { collection in
            if collection.contains(title.id) {
                collection.shows.removeAll { $0.id == title.id }
            } else {
                collection.shows.insert(title, at: 0)
            }
        }
    }

    /// Puts a show to another place of the order by hand.
    func move(_ showId: String, to index: Int, in id: ShowCollection.ID) {
        change(id) { collection in
            guard let old = collection.shows.firstIndex(where: { $0.id == showId }),
                  collection.shows.indices.contains(index) else { return }
            collection.shows.insert(collection.shows.remove(at: old), at: index)
        }
    }

    /// Adds collections of a backup. Known ones only get the shows they do not have yet.
    func add(_ others: [ShowCollection]) {
        for other in others {
            let index = collections.firstIndex { $0.id == other.id }
            if index == nil && isFull { continue }
            var collection = index.map { collections[$0] } ?? other
            var known = Set(index == nil ? [] : collection.shows.map(\.id))
            let new = other.shows.filter { known.insert($0.id).inserted }
            collection.shows = index == nil ? new : collection.shows + new
            if let index {
                collections[index] = collection
            } else {
                collections.append(collection)
            }
        }
    }

    /// What other devices have changed. The shows of a collection come on their own, so two devices can add some at the
    /// same time.
    func bring(_ others: [ShowCollection], removing ids: Set<String>) {
        var changed = collections.filter { !ids.contains($0.id.uuidString) }
        for var other in others {
            if let index = changed.firstIndex(where: { $0.id == other.id }) {
                other.shows = changed[index].shows
                changed[index] = other
            } else {
                changed.append(other)
            }
        }
        collections = changed.sorted { $0.createdAt < $1.createdAt }
    }

    /// The ids are those of the synced file, see `ShowCollection.entryId`.
    func bringShows(_ others: [CollectionShow], removing ids: Set<String>) {
        for other in others { positions[other.entryId] = other.position }
        let places = positions
        collections = collections.map { collection in
            let new = others.filter { $0.collectionId == collection.id.uuidString }.map(\.title)
            let replaced = ids.union(new.map { collection.entryId(of: $0.id) })
            var changed = collection
            changed.shows = (collection.shows.filter { !replaced.contains(collection.entryId(of: $0.id)) } + new).sorted {
                let (first, second) = (collection.entryId(of: $0.id), collection.entryId(of: $1.id))
                return (places[first] ?? 0, first) < (places[second] ?? 0, second)
            }
            return changed
        }
    }

    /// Whoever deletes a collection does not delete its shows. They stay in the synced file and are back if another device
    /// brings the collection back.
    private func noteChanges(since old: [ShowCollection]) {
        changes.note(from: Self.withoutShows(old), to: Self.withoutShows(collections))

        let oldPositions = positions
        positions = Self.positions(of: collections, known: oldPositions)
        let ids = Set(collections.map(\.id.uuidString))
        let isInCollection = { (entryId: String) in ids.contains(String(entryId.prefix { $0 != "/" })) }
        showChanges.forget { id, change in !isInCollection(id) && !change.isDeleted }
        showChanges.note(from: oldPositions.filter { isInCollection($0.key) }, to: positions)
    }

    private static func withoutShows(_ collections: [ShowCollection]) -> [String: ShowCollection] {
        collections.keyed(by: \.id.uuidString).mapValues { collection in
            var collection = collection
            collection.shows = []
            return collection
        }
    }

    private func change(_ id: ShowCollection.ID, _ edit: (inout ShowCollection) -> Void) {
        guard let index = collections.firstIndex(where: { $0.id == id }) else { return }
        edit(&collections[index])
    }
}

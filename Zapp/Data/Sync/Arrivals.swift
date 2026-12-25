import Foundation

/// The entries of the file for one profile, read and ready to be stored. Leaves out what this version can not read, it
/// stays in the file.
nonisolated struct Arrivals: Sendable {
    /// What changes in one list of the device.
    nonisolated struct List<Value: Sendable>: Sendable {
        var values: [String: Value] = [:]
        var removed: Set<String> = []
        /// Also of the entries that are the same on both sides.
        var changes: [String: EntryChange] = [:]
    }

    /// What will be on the device for one profile, and what is there now.
    nonisolated struct Source: Sendable {
        /// A damaged entry could be larger than everything else together.
        private static let longestValue = 100_000

        let inFile: SyncProfile
        let snapshot: ProfileSnapshot
        let isKids: Bool
        /// Also what has not changed, because a newer version of the app understands more of it.
        let readsAll: Bool

        func list<Value: Sendable>(_ name: String, read: (_ id: String, JSONValue) throws -> Value?) -> List<Value> {
            var list = List<Value>()
            for (id, entry) in inFile[name] ?? [:] {
                if readsAll || !entry.isSameChange(as: snapshot.lists[name]?[id]) {
                    if let json = entry.value {
                        guard isAllowed(json, in: name), let value = try? read(id, .object(json)) else { continue }
                        list.values[id] = value
                    } else {
                        list.removed.insert(id)
                    }
                }
                list.changes[id] = entry.change
            }
            return list
        }

        private func isAllowed(_ value: [String: JSONValue], in name: String) -> Bool {
            if isKids && SyncValues.isFromClassicSearch(value, in: name) { return false }
            guard let data = try? JSONEncoder().encode(value) else { return false }
            return data.count <= Self.longestValue || String(decoding: data, as: UTF8.self).utf16.count <= Self.longestValue
        }
    }

    let source: Source
    let saved: List<SavedTitle>
    let progress: List<BackupProgress>
    let history: List<HistoryEntry>
    let followed: List<CatalogItem>
    let collections: List<ShowCollection>
    let collectionShows: List<CollectionShow>

    init(_ source: Source) {
        self.source = source
        saved = source.list(SyncList.saved) { id, json in
            let title = try json.decoded(as: SavedTitle.self)
            return title.id == id ? title : nil
        }
        progress = source.list(SyncList.progress) { id, json in
            let progress = try json.decoded(as: BackupProgress.self)
            return progress.show.id == id && progress.isPlausible ? progress : nil
        }
        history = source.list(SyncList.history) { id, json in
            let entry = try json.decoded(as: HistoryEntry.self)
            return entry.id.uuidString == id && entry.isPlausible ? entry : nil
        }
        followed = source.list(SyncList.followed) { id, json in
            let item = try json.asObject?["item"]?.decoded(as: CatalogItem.self)
            return item?.libraryId == id ? item : nil
        }
        collections = source.list(SyncList.collections) { id, json in
            let collection = try json.decoded(as: ShowCollection.self)
            return collection.id.uuidString == id ? collection : nil
        }
        let known = Set(collections.changes.filter { !$0.value.isDeleted }.keys)
        collectionShows = source.list(SyncList.collectionShows) { id, json in
            let title = try json.decoded(as: SavedTitle.self)
            let show = CollectionShow(
                collectionId: String(id.prefix { $0 != "/" }), title: title, position: SyncValues.position(in: json.asObject ?? [:])
            )
            // Another device can have deleted the collection
            return show.entryId == id && known.contains(show.collectionId) ? show : nil
        }
    }
}

extension ProfileSession {
    /// Call it right before `bring`, a long history would hold up the app there.
    func prepare(for arrivals: Arrivals) async throws {
        let (values, removed, _) = arriving(arrivals.history, SyncList.history, arrivals)
        if !values.isEmpty || !removed.isEmpty { try await history.prepare(values, removing: removed) }
    }

    /// Leaves alone what the user has changed since the snapshot, that comes with the next sync.
    func bring(_ arrivals: Arrivals) {
        bring(arrivals.saved, SyncList.saved, arrivals) { savedItems.bring($0, removing: $1) }
        bring(arrivals.progress, SyncList.progress, arrivals) { library.bring($0, removing: $1) }
        bring(arrivals.history, SyncList.history, arrivals) { history.bring($0, removing: $1) }
        bring(arrivals.followed, SyncList.followed, arrivals) { following.bring($0, removing: $1) }
        // The collections have to be there before their shows
        bring(arrivals.collections, SyncList.collections, arrivals) { collections.bring($0, removing: $1) }
        bring(arrivals.collectionShows, SyncList.collectionShows, arrivals) { collections.bringShows($0, removing: $1) }
        // Can only be read here, and nobody has many of them
        let rows = arrivals.source.list(SyncList.ownRows) { id, json in
            let row = try json.decoded(as: OwnRow.self)
            return row.id.uuidString == id ? row : nil
        }
        bring(rows, SyncList.ownRows, arrivals) { ownRows.bring($0, removing: $1) }
    }

    /// Without what the user has changed since the snapshot, the oldest change comes first.
    private func arriving<Value>(
        _ list: Arrivals.List<Value>, _ name: String, _ arrivals: Arrivals
    ) -> (values: [Value], removed: Set<String>, changes: [String: EntryChange]) {
        let now = changes[name]?.all ?? [:], before = arrivals.source.snapshot.changes[name] ?? [:]
        let arrived = list.changes.filter { id, _ in now[id] == before[id] }
        let ids = arrived.sorted { ($0.value.changedAt, $0.key) < ($1.value.changedAt, $1.key) }.map(\.key)
        return (ids.compactMap { list.values[$0] }, list.removed.intersection(ids), arrived)
    }

    private func bring<Value>(
        _ list: Arrivals.List<Value>, _ name: String, _ arrivals: Arrivals, store: ([Value], Set<String>) -> Void
    ) {
        guard let changes = self.changes[name] else { return }
        let before = arrivals.source.snapshot.changes[name] ?? [:]
        let (values, removed, arrived) = arriving(list, name, arrivals)
        if !values.isEmpty || !removed.isEmpty { store(values, removed) }

        // The store can have noted the time of now for all of this
        changes.bring(arrived)
        // What was changed here but was gone before it could be sent, for example because the list was full
        let sent = arrivals.source.snapshot.lists[name] ?? [:]
        changes.forget { id, change in change.changedBy == nil && !change.isDeleted && change == before[id] && sent[id] == nil }
    }
}

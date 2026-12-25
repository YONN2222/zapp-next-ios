import Foundation

/// What a profile has on this device, in the lists of the synced file.
nonisolated struct ProfileSnapshot: Sendable {
    var lists: SyncProfile = [:]
    /// By the name of the list and the id of the entry, to see later what has changed since then.
    var changes: [String: [String: EntryChange]] = [:]
}

extension ProfileSession {
    /// When something was changed, by the names of the lists.
    var changes: [String: ListChanges] {
        [
            SyncList.saved: savedItems.changes,
            SyncList.progress: library.changes,
            SyncList.history: history.changes,
            SyncList.followed: following.changes,
            SyncList.collections: collections.changes,
            SyncList.collectionShows: collections.showChanges,
            SyncList.ownRows: ownRows.changes
        ]
    }

    /// - Parameter profile: The one of this session, its name and picture are synced too.
    func snapshot(of profile: Profile, deviceId: String) async throws -> ProfileSnapshot {
        try await history.load()
        history.save()
        var changes = self.changes.mapValues(\.all)
        changes[SyncList.profile] = profile.change.map { [SyncList.profile: $0] }
        let content = ProfileContent(
            profile: profile,
            saved: savedItems.titles,
            progress: library.startedShows.map(BackupProgress.init).filter(\.isPlausible),
            history: history.entries.filter(\.isPlausible),
            followed: following.series.map(\.item),
            collections: collections.collections,
            positions: collections.positions,
            ownRows: try ownRows.rows.map { try JSONValue(encoding: $0) },
            changes: changes,
            deviceId: deviceId
        )
        return try await awayFromMainActor { try content.snapshot() }
    }

    var isEmpty: Bool {
        savedItems.titles.isEmpty && library.startedShows.isEmpty && history.entries.isEmpty && following.series.isEmpty
            && collections.collections.isEmpty && ownRows.rows.isEmpty
    }

    /// Something that is not synced: a download, a reminder, a search or a changed setting. The page that was opened last
    /// is only noted by the app itself.
    var hasLocalData: Bool {
        let suite = ProfileStorage(profileId: profileId).suite
        let settings = Set(defaults.persistentDomain(forName: suite)?.keys.map { $0 } ?? []).subtracting(["lastDestination", "ownRows"])
        return !settings.isEmpty || !library.downloads.isEmpty || !reminders.reminders.isEmpty || !searches.entries.isEmpty
    }
}

/// A copy of the lists that can leave the main actor, because a long history takes a moment.
private nonisolated struct ProfileContent: Sendable {
    let profile: Profile
    let saved: [SavedTitle]
    let progress: [BackupProgress]
    let history: [HistoryEntry]
    let followed: [CatalogItem]
    let collections: [ShowCollection]
    let positions: [String: Int]
    let ownRows: [JSONValue]
    let changes: [String: [String: EntryChange]]
    let deviceId: String

    private struct Value {
        let id: String
        /// For entries that are older than the sync itself.
        let time: Date
        var json: [String: JSONValue]
    }

    func snapshot() throws -> ProfileSnapshot {
        let begin = Date(timeIntervalSince1970: 0)
        var emptyCollections = collections
        for index in emptyCollections.indices { emptyCollections[index].shows = [] }

        var values = [
            SyncList.saved: try encode(saved, id: \.id, time: \.savedAt),
            SyncList.progress: try encode(progress, id: \.show.id, time: \.playedAt),
            SyncList.history: try encode(history, id: \.id.uuidString, time: \.end),
            SyncList.followed: try encode(followed, id: \.libraryId, time: { _ in begin }).map { value in
                Value(id: value.id, time: value.time, json: ["item": .object(value.json)])
            },
            SyncList.collections: try encode(emptyCollections, id: \.id.uuidString, time: \.createdAt),
            SyncList.ownRows: ownRows.compactMap(\.asObject).map { row in
                Value(id: row["id"]?.asText ?? "", time: begin, json: row)
            },
            SyncList.profile: [Value(
                id: SyncList.profile, time: begin,
                json: SyncValues.profile(name: profile.name, picture: profile.picture, isKids: profile.isKids)
            )]
        ]
        // The shows are a list of their own, so two devices can add some at the same time
        values[SyncList.collectionShows] = try collections.flatMap { collection in
            try encode(collection.shows, id: { collection.entryId(of: $0.id) }, time: \.savedAt).map { value in
                var value = value
                value.json["position"] = .whole(positions[value.id] ?? 0)
                return value
            }
        }

        var lists: SyncProfile = [:]
        for (name, values) in values { lists[name] = entries(values, changes: changes[name] ?? [:]) }
        return ProfileSnapshot(lists: lists, changes: changes)
    }

    /// All at once, that is much faster than one by one.
    private func encode<Item: Encodable>(_ items: [Item], id: (Item) -> String, time: (Item) -> Date) throws -> [Value] {
        guard case .list(let list) = try JSONValue(encoding: items) else { return [] }
        return zip(items, list).map { item, json in Value(id: id(item), time: time(item), json: json.asObject ?? [:]) }
    }

    private func entries(_ values: [Value], changes: [String: EntryChange]) -> SyncEntries {
        var entries: SyncEntries = [:]
        for (id, change) in changes where change.isDeleted {
            entries[id] = SyncEntry(changedAt: change.changedAt, changedBy: change.changedBy ?? deviceId)
        }
        for value in values {
            let change = changes[value.id]
            entries[value.id] = SyncEntry(
                changedAt: change?.changedAt ?? value.time.syncTime, changedBy: change?.changedBy ?? deviceId, value: value.json
            )
        }
        return entries
    }
}

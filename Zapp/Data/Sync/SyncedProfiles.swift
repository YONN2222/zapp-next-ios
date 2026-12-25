import Foundation

/// Adds, changes and deletes the profiles of this device as in the synced file.
@MainActor
struct SyncedProfiles {
    let profiles: ProfileStore
    let state: SyncState

    /// Returns a problem if there is no room for all profiles.
    ///
    /// - Parameter readsAll: Also what is on this device already, a newer version of the app understands more of it.
    func bring(_ merged: SyncFile, snapshots: [String: ProfileSnapshot], readsAll: Bool) async throws -> SyncProblem? {
        let profileIds = Dictionary(state.links.map { id, fileId in (fileId, id) }) { first, _ in first }
        var problem: SyncProblem?

        for (fileId, lists) in merged.profiles.sorted(by: { $0.key < $1.key }) {
            let knownId = profileIds[fileId]
            if let knownId, state.onlyHere.contains(knownId) { continue }
            if lists.isDeleted {
                if let knownId { delete(knownId) }
                continue
            }
            // The user can have deleted it a moment ago
            if knownId == nil && (!isReadable(lists.profileEntry) || state.deletedProfiles[fileId] != nil) { continue }
            guard let id = knownId ?? create(lists.profileEntry, fileId: fileId) else {
                problem = .tooManyProfiles
                continue
            }
            try await bring(lists, to: id, snapshot: snapshots[id] ?? ProfileSnapshot(), readsAll: readsAll)
        }
        return problem
    }

    private func bring(_ lists: SyncProfile, to id: String, snapshot: ProfileSnapshot, readsAll: Bool) async throws {
        guard let isKids = find(id)?.isKids else { return }
        let source = Arrivals.Source(inFile: lists, snapshot: snapshot, isKids: isKids, readsAll: readsAll)
        let arrivals = try await awayFromMainActor { Arrivals(source) }

        guard let session = find(id).map(profiles.session) else { return }
        try await session.prepare(for: arrivals)
        // The user can have deleted or renamed it in the meantime
        guard let profile = find(id) else { return }
        session.bring(arrivals)
        let isUntouched = profile.change == snapshot.changes[SyncList.profile]?[SyncList.profile]
        if let entry = lists.profileEntry, isUntouched, readsAll || profile.change != entry.change {
            takeOver(entry, for: profile)
        }
    }

    /// Name and picture of the file.
    func takeOver(_ entry: SyncEntry, for profile: Profile) {
        profiles.updateSynced(
            profile.id, name: entry.value?["name"]?.asText ?? "", picture: picture(of: entry) ?? profile.picture, change: entry.change
        )
    }

    /// One that has to stay belongs only to this device from now on.
    private func delete(_ id: String) {
        state.forgetLink(id)
        if !profiles.deleteSynced(id) { state.setOnlyHere(state.onlyHere.union([id])) }
    }

    /// Nil if there is no room.
    private func create(_ entry: SyncEntry?, fileId: String) -> String? {
        guard let entry, let value = entry.value else { return nil }
        let profile = profiles.createSynced(
            name: value["name"]?.asText ?? "", picture: picture(of: entry) ?? profiles.nextPicture,
            isKids: value["isKids"]?.asFlag == true, change: entry.change
        )
        if let profile { state.setLinks(state.links.merging([profile.id: fileId]) { $1 }) }
        return profile?.id
    }

    /// If it does not say whether it is for children, it must not become one for adults.
    private func isReadable(_ entry: SyncEntry?) -> Bool {
        guard let value = entry?.value, let name = value["name"]?.asText else { return false }
        return !name.allSatisfy(\.isWhitespace) && value["isKids"]?.asFlag != nil
    }

    private func picture(of entry: SyncEntry) -> String? {
        entry.value?["picture"]?.asText.flatMap { Profile.pictures.contains($0) ? $0 : nil }
    }

    private func find(_ id: String) -> Profile? {
        profiles.profiles.first { $0.id == id }
    }
}

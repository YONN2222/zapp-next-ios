import Foundation

/// Reads the file, merges it with this device, writes it and brings the result onto the device.
@MainActor
struct SyncRun {
    let profiles: ProfileStore
    let state: SyncState

    private var syncedProfiles: SyncedProfiles { SyncedProfiles(profiles: profiles, state: state) }
    private var profilesToSync: [Profile] { profiles.profiles.filter { !state.onlyHere.contains($0.id) } }

    /// This device has something that is not in the file yet.
    func hasNewChanges() async -> Bool {
        if !state.comingBack.isEmpty || state.deletedProfiles.values.contains(where: { $0.changedBy == nil }) { return true }
        for profile in profilesToSync {
            await Task.yield()
            if hasNewChanges(profile) { return true }
        }
        return false
    }

    /// As long as somebody keeps them no profile reads its lists again. The app can go on in between.
    private func openSessions() async -> [ProfileSession] {
        var sessions: [ProfileSession] = []
        for profile in profilesToSync {
            await Task.yield()
            sessions.append(profiles.session(of: profile))
        }
        return sessions
    }

    private func hasNewChanges(_ profile: Profile) -> Bool {
        let session = profiles.session(of: profile)
        session.history.save()
        guard state.links[profile.id] != nil else { return !session.isEmpty }
        let isRenamed = profile.change != nil && profile.change?.changedBy == nil
        return isRenamed || session.changes.values.contains(where: \.hasNew)
    }

    /// Returns a problem that did not stop it. Throws `ChangedMeanwhile` if another device was faster.
    func once(_ remoteFile: WebDavFile) async throws -> SyncProblem? {
        let sessions = await openSessions()
        defer { withExtendedLifetime(sessions) {} }
        // Without a change here an unchanged file does not have to be loaded
        let seen = await hasNewChanges() ? nil : state.seenVersion
        let remote = try await remoteFile.read(knownVersion: seen?.file)
        if let remote, remote.data == nil {
            try await deleteUnusedProfile()
            return seen?.problem
        }

        let file = try await Self.file(in: remote)
        var snapshots: [String: ProfileSnapshot] = [:]
        for profile in profilesToSync { snapshots[profile.id] = try await snapshot(of: profile) }

        let known = knownLinks(in: file)
        let localProfiles = profiles.profiles.map { describe($0, snapshots[$0.id] ?? ProfileSnapshot()) }
        let links = SyncLinks.find(
            for: localProfiles, known: known, onlyHere: state.onlyHere, deletedHere: Set(state.deletedProfiles.keys), in: file
        ) { UUID().uuidString }
        let joined = links.filter { id, fileId in known[id] != fileId }
        for profile in profilesToSync {
            guard let fileId = joined[profile.id] else { continue }
            profiles.session(of: profile).changes.values.forEach { $0.forgetDeletions() }
            var snapshot = try await snapshot(of: profile)
            snapshot.lists = snapshot.lists.keepingEverything(against: file.profiles[fileId] ?? [:])
            snapshots[profile.id] = snapshot
        }
        let sent = snapshots.filter { links[$0.key] != nil }
        // The user has deleted a profile or switched it off in the meantime
        guard sent.keys.allSatisfy({ id in profilesToSync.contains { $0.id == id } }) else { throw ChangedMeanwhile() }
        // A new profile has to keep its id, even if it is deleted from now on or the app ends before the answer arrives
        setLinks(known.merging(links.filter { file.profiles[$0.value] == nil }) { $1 })

        let own = ownFile(sent, links: links)
        let (merged, newData) = try await awayFromMainActor {
            let merged = file.merged(with: own.keepingUnknownFields(of: file))
            return (merged, merged == file ? nil : try merged.data())
        }
        var version = remote?.version
        if let newData {
            do {
                version = try await remoteFile.write(newData, replacing: remote?.version)
            } catch where !(error is ChangedMeanwhile || error is CancellationError) {
                // For example because the cloud is full: what the others have changed still arrives
                let others = merged.onlyChanges(in: file, except: Set(joined.values))
                _ = try await syncedProfiles.bring(others, snapshots: sent, readsAll: false)
                throw error
            }
        }

        setLinks(links)
        state.noteDeletions(in: merged)
        var problem = try await syncedProfiles.bring(merged, snapshots: sent, readsAll: state.isUpdated)
        let bytes = (newData ?? remote?.data)?.count ?? 0
        if problem == nil && bytes > SyncClient.almostTooManyBytes { problem = .almostTooLarge }
        try await deleteUnusedProfile()
        state.forgetComingBack(snapshots.keys)
        state.noteSeen(version, problem: problem)
        return problem
    }

    static func file(in remote: WebDavFile.Content?) async throws -> SyncFile {
        guard let data = remote?.data else { return SyncFile() }
        return try await awayFromMainActor { try SyncFile(data: data) }
    }

    func snapshot(of profile: Profile) async throws -> ProfileSnapshot {
        try await profiles.session(of: profile).snapshot(of: profile, deviceId: state.deviceId)
    }

    func describe(_ profile: Profile, _ snapshot: ProfileSnapshot) -> LocalProfile {
        LocalProfile(
            id: profile.id, name: profile.name, isKids: profile.isKids, isEmpty: snapshot.lists.hasNoContent,
            hasLocalData: profiles.session(of: profile).hasLocalData
        )
    }

    /// A profile that was only here while another device has deleted it becomes a new one.
    private func knownLinks(in file: SyncFile) -> [String: String] {
        state.links.filter { id, fileId in !(state.comingBack.contains(id) && file.profiles[fileId]?.isDeleted == true) }
    }

    /// One of the profiles can have been deleted in the meantime.
    private func setLinks(_ links: [String: String]) {
        state.setLinks(links.filter { id, _ in profiles.profiles.contains { $0.id == id } })
    }

    private func ownFile(_ sent: [String: ProfileSnapshot], links: [String: String]) -> SyncFile {
        var file = SyncFile()
        for (id, snapshot) in sent {
            if let fileId = links[id] { file.profiles[fileId] = snapshot.lists }
        }
        for (fileId, change) in state.deletedProfiles {
            let deletion = SyncEntry(changedAt: change.changedAt, changedBy: change.changedBy ?? state.deviceId)
            file.profiles[fileId] = [SyncList.profile: [SyncList.profile: deletion]]
        }
        return file
    }

    /// The one this device has started with. The open one stays until somebody opens another.
    private func deleteUnusedProfile() async throws {
        guard !state.links.isEmpty else { return }
        for profile in profilesToSync where state.links[profile.id] == nil && profile.id != profiles.session.profileId {
            if describe(profile, try await snapshot(of: profile)).isUnused {
                profiles.deleteSynced(profile.id)
                return
            }
        }
    }
}

private nonisolated extension SyncFile {
    /// Without what was changed on this device, that still has to be sent.
    func onlyChanges(in file: SyncFile, except newProfiles: Set<String>) -> SyncFile {
        var result = SyncFile()
        for (profileId, lists) in profiles where !newProfiles.contains(profileId) {
            for (name, entries) in lists {
                let known = file.profiles[profileId]?[name] ?? [:]
                result.profiles[profileId, default: [:]][name] = entries.filter { $0.value.isSameChange(as: known[$0.key]) }
            }
        }
        return result
    }
}

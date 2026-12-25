import Combine
import Foundation

/// What an import does with one profile of the file. The page shows it before anything happens.
struct BackupChange: Identifiable {
    let id = UUID()
    let profile: BackupProfile
    /// The profile with the same name on this device. Nil adds a new one.
    var target: Profile?
    let newSaved: Int
    let newProgress: Int
    let newHistory: Int
}

nonisolated enum BackupImportError: Error {
    /// There would be more profiles than allowed.
    case tooManyProfiles
    /// There is a new kids profile in the file, but nobody has chosen a PIN on this device.
    case needsPin
}

extension ProfileStore {
    /// All profiles, or only the one with this id.
    func makeBackup(of id: String? = nil, now: Date = Date()) -> BackupFile {
        BackupFile(
            createdAt: now,
            device: StoredSettings.values(in: device, where: StoredSettings.ofDevice.contains),
            profiles: profiles.filter { id == nil || $0.id == id }.map(backupProfile)
        )
    }

    func changes(by file: BackupFile) -> [BackupChange] {
        file.profiles.map { profile in
            let target = profiles.first { $0.name.lowercased() == profile.name.lowercased() && $0.isKids == profile.isKids }
            let session = target.map { self.session(of: $0) }
            let savedIds = Set(session?.savedItems.titles.map(\.id) ?? [])
            let historyIds = Set(session?.history.entries.map(\.id) ?? [])
            return BackupChange(
                profile: profile,
                target: target,
                newSaved: profile.saved.count { !savedIds.contains($0.id) },
                newProgress: session?.library.newer(profile.progress).count ?? profile.progress.count,
                newHistory: profile.history.count { !historyIds.contains($0.id) }
            )
        }
    }

    /// Only adds: nothing on the device is removed, and the newer progress wins.
    /// Either all changes are made or, with an error, none.
    func apply(_ changes: [BackupChange], of file: BackupFile) throws {
        let added = changes.filter { $0.target == nil }
        guard profiles.count + added.count <= Self.maximumCount else { throw BackupImportError.tooManyProfiles }
        guard kidsPin.isSet || !added.contains(where: \.profile.isKids) else { throw BackupImportError.needsPin }

        for change in changes {
            let profile = change.profile
            let picture = Profile.pictures.contains(profile.picture) ? profile.picture : nextPicture
            let name = profile.name.allSatisfy(\.isWhitespace) ? String(localized: "my_profile") : profile.name
            guard let target = change.target ?? create(name: name, picture: picture, isKids: profile.isKids) else { continue }

            let session = self.session(of: target)
            // The screens of the active profile read the settings again
            session.settings.objectWillChange.send()
            StoredSettings.addMissing(profile.settings, to: session.defaults, where: StoredSettings.belongsToProfile)
            session.ownRows.add(profile.ownRows)
            session.savedItems.add(profile.saved)
            session.collections.add(profile.collections ?? [])
            session.library.add(profile.progress)
            session.history.add(profile.history)
            profile.followed?.reversed().forEach(session.following.follow)
        }
        session.settings.objectWillChange.send()
        StoredSettings.addMissing(file.device, to: device, where: StoredSettings.ofDevice.contains)
    }

    private func backupProfile(_ profile: Profile) -> BackupProfile {
        let session = self.session(of: profile)
        session.history.save()
        let followed = session.following.series.map(\.item)
        let collections = session.collections.collections
        return BackupProfile(
            name: profile.name,
            picture: profile.picture,
            isKids: profile.isKids,
            settings: StoredSettings.values(in: session.defaults, where: StoredSettings.belongsToProfile),
            ownRows: session.ownRows.rows,
            saved: session.savedItems.titles,
            progress: session.library.startedShows.map(BackupProgress.init),
            history: session.history.entries,
            followed: followed.isEmpty ? nil : followed,
            collections: collections.isEmpty ? nil : collections
        )
    }
}

extension BackupProgress {
    init(_ started: PersistedMediathekShow) {
        self.init(
            show: started.show, position: started.playbackPosition, duration: started.videoDuration,
            playedAt: started.lastPlayedBackAt ?? started.updatedAt
        )
    }
}

import Foundation

// The Android app merges in the same way and is tested with the same examples, see "Sync" in the fixtures.

/// Two devices can change something in the same millisecond, then the id of the device decides. The first one stays if
/// it is the same change.
nonisolated func newest(_ first: SyncEntry, _ second: SyncEntry) -> SyncEntry {
    if first.changedAt != second.changedAt { return second.changedAt > first.changedAt ? second : first }
    // Compared like on Android, not by the rules of a language
    return first.changedBy.utf16.lexicographicallyPrecedes(second.changedBy.utf16) ? second : first
}

nonisolated extension SyncFile {
    /// The newest change of every entry. The order of the files does not matter, except for what only a newer app
    /// understands: that has no time, so the one of this file stays.
    func merged(with other: SyncFile) -> SyncFile {
        var result = SyncFile(
            profiles: profiles.merging(other.profiles, uniquingKeysWith: Self.merged).mapValues(Self.withoutDataIfDeleted),
            others: JSONValue.object(other.others).updated(with: .object(others)).asObject ?? others
        )
        // None of the data of a deleted profile stays
        if var unknown = result.others["profiles"]?.asObject {
            for (id, profile) in result.profiles where profile.isDeleted { unknown[id] = nil }
            result.others["profiles"] = unknown.isEmpty ? nil : .object(unknown)
        }
        return result
    }

    /// Nothing brings a deleted profile back, whatever was changed in it later.
    private static func merged(_ first: SyncProfile, _ second: SyncProfile) -> SyncProfile {
        let deletions = [first, second].filter(\.isDeleted).compactMap(\.profileEntry)
        guard let deletion = deletions.first else {
            return first.merging(second) { $0.merging($1, uniquingKeysWith: newest) }
        }
        return [SyncList.profile: [SyncList.profile: deletions.dropFirst().reduce(deletion, newest)]]
    }

    private static func withoutDataIfDeleted(_ profile: SyncProfile) -> SyncProfile {
        guard profile.isDeleted, let deletion = profile.profileEntry else { return profile }
        return [SyncList.profile: [SyncList.profile: deletion]]
    }
}

nonisolated extension [String: SyncEntries] {
    /// A profile that joins one of the file for the first time loses nothing: what it has stays, even if another device
    /// has deleted the same thing later. And what was deleted here before is not deleted there.
    func keepingEverything(against inFile: SyncProfile) -> SyncProfile {
        var result: SyncProfile = [:]
        for (name, entries) in self {
            for (id, entry) in entries where !entry.isDeleted {
                var kept = entry
                if let other = inFile[name]?[id], other.isDeleted, other.changedAt >= entry.changedAt {
                    kept.changedAt = Swift.min(other.changedAt + 1, EntryChange.latest)
                }
                result[name, default: [:]][id] = kept
            }
        }
        return result
    }
}

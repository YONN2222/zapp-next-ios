import Foundation

/// A profile on this device, as far as it matters for finding it in the file.
nonisolated struct LocalProfile: Identifiable, Equatable, Sendable {
    /// What the first profile is called in every language of both apps, until somebody changes it.
    private static let defaultNames = ["mein profil", "my profile"]

    let id: String
    let name: String
    let isKids: Bool
    /// Nothing is saved, watched or followed, and it has no collection and no own row.
    let isEmpty: Bool
    /// Something that is not synced: a download, a reminder, a search or a changed setting.
    var hasLocalData = false

    /// The one every new device starts with. It can become one of the file without losing anything.
    var isNew: Bool { isEmpty && !isKids && Self.comparable(name) == Self.defaultNames[0] }

    /// Nobody would miss it.
    var isUnused: Bool { isNew && !hasLocalData }

    /// Both have the same name, and both are for children or both are not.
    func isSame(as other: SyncProfile) -> Bool {
        guard let value = other.profileEntry?.value else { return false }
        return Self.comparable(value["name"]?.asText ?? "") == Self.comparable(name) && value["isKids"]?.asFlag == isKids
    }

    /// The default names are the same one, and so are "ü" as one character and as "u" with two dots.
    private static func comparable(_ name: String) -> String {
        let name = name.precomposedStringWithCanonicalMapping.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return defaultNames.contains(name) ? defaultNames[0] : name
    }
}

nonisolated enum SyncLinks {
    /// Finds out which profile of the device is which one in the file: its id there by its id here.
    ///
    /// - Parameters:
    ///   - known: The result of the last time. If the file does not know the id, because somebody has started a new one,
    ///     the name counts too.
    ///   - onlyHere: Ids of profiles that stay on the device, they never get a new id.
    ///   - deletedHere: Ids in the file. It may not know that yet, and a new profile with the same name is another one.
    /// - Returns: Missing are only those of `onlyHere` and empty ones, which are not written before there is something in them.
    static func find(
        for profiles: [LocalProfile], known: [String: String], onlyHere: Set<String>, deletedHere: Set<String>, in file: SyncFile,
        createId: () -> String
    ) -> [String: String] {
        var links = known.filter { id, fileId in file.profiles[fileId] != nil && profiles.contains { $0.id == id } }
        let candidates = file.profiles.filter { !deletedHere.contains($0.key) }.sorted { $0.key < $1.key }

        for profile in profiles where links[profile.id] == nil {
            let taken = Set(links.values)
            if let same = candidates.first(where: { !taken.contains($0.key) && profile.isSame(as: $0.value) }) {
                links[profile.id] = same.key
            } else if let fileId = known[profile.id] {
                links[profile.id] = fileId
            } else if !onlyHere.contains(profile.id) && !profile.isEmpty {
                links[profile.id] = createId()
            }
        }
        return links
    }

    /// If the open profile is the one every new device starts with, it becomes one of the file, and somebody has to say
    /// which. Without those for children, because they have no settings. Empty if there is no choice.
    static func choices(for openProfile: LocalProfile, links: [String: String], in file: SyncFile) -> [String] {
        guard openProfile.isNew, links[openProfile.id] == nil else { return [] }
        let taken = Set(links.values)
        return file.profiles
            .filter { id, profile in profile.profileEntry?.value?["isKids"]?.asFlag == false && !taken.contains(id) }
            .keys.sorted()
    }
}

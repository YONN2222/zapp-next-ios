import Foundation

/// Names of the lists in the synced file. A newer app can have more of them.
nonisolated enum SyncList {
    /// Has a single entry with the same name. Without a value the profile is deleted.
    static let profile = "profile"
    static let saved = "saved"
    static let progress = "progress"
    static let history = "history"
    static let followed = "followed"
    static let collections = "collections"
    static let collectionShows = "collectionShows"
    static let ownRows = "ownRows"
}

/// One thing of a list, for example a saved title.
nonisolated struct SyncEntry: Equatable, Sendable {
    /// In milliseconds since 1970.
    var changedAt: Int
    /// Id of the device that has changed it.
    let changedBy: String
    /// Nil if it was deleted.
    var value: [String: JSONValue]?
    /// Fields next to the known ones that only a newer app understands.
    var others: [String: JSONValue] = [:]

    var isDeleted: Bool { value == nil }
    var change: EntryChange { EntryChange(changedAt: changedAt, changedBy: changedBy, isDeleted: isDeleted) }

    func isSameChange(as other: SyncEntry?) -> Bool {
        changedAt == other?.changedAt && changedBy == other?.changedBy
    }
}

/// The entries of a list by their id.
typealias SyncEntries = [String: SyncEntry]
/// Everything of one profile, the lists by their name.
typealias SyncProfile = [String: SyncEntries]

nonisolated extension [String: SyncEntries] {
    var profileEntry: SyncEntry? { self[SyncList.profile]?[SyncList.profile] }
    var isDeleted: Bool { profileEntry?.isDeleted == true }
    /// Nothing is saved, watched or followed. Name and picture do not count.
    var hasNoContent: Bool {
        allSatisfy { name, entries in name == SyncList.profile || entries.values.allSatisfy(\.isDeleted) }
    }
}

/// The file with which all devices of the user stay the same. Android reads and writes the same one.
nonisolated struct SyncFile: Equatable, Sendable {
    nonisolated enum ReadError: Error {
        case broken, newer
    }

    static let format = "zapp-sync"
    /// Goes up as soon as an app with the old number could not merge the file any more.
    static let version = 1

    /// By their id in the file, which is not the id on the device. Lists without entries are left out.
    var profiles: [String: SyncProfile] = [:]
    /// What is left of the file without the entries. Only a newer app understands it.
    var others: [String: JSONValue] = [:]
}

nonisolated extension SyncFile {
    init(data: Data) throws {
        guard case .object(var file)? = try? JSONValue(data: data),
              file.removeValue(forKey: "format") == .text(Self.format),
              case .whole(let version)? = file.removeValue(forKey: "version") else { throw ReadError.broken }
        guard version <= Self.version else { throw ReadError.newer }
        guard case .object(let profiles)? = file.removeValue(forKey: "profiles") else { throw ReadError.broken }

        others = file
        var unknownProfiles: [String: JSONValue] = [:]
        for (id, json) in profiles {
            guard let lists = json.asObject else {
                unknownProfiles[id] = json
                continue
            }
            let (known, unknown) = try Self.readProfile(lists)
            if !known.isEmpty { self.profiles[id] = known }
            if !unknown.isEmpty { unknownProfiles[id] = .object(unknown) }
        }
        if !unknownProfiles.isEmpty { others["profiles"] = .object(unknownProfiles) }
    }

    private static func readProfile(_ json: [String: JSONValue]) throws -> (SyncProfile, unknown: [String: JSONValue]) {
        var profile: SyncProfile = [:]
        var unknown: [String: JSONValue] = [:]
        for (name, json) in json {
            guard let list = json.asObject else {
                unknown[name] = json
                continue
            }
            var entries: SyncEntries = [:]
            let isEntry = { (json: JSONValue) in json.asObject.map { $0["changedAt"] != nil || $0["changedBy"] != nil } == true }
            for (id, json) in list where isEntry(json) {
                let id = fileId(id, in: name)
                let entry = try readEntry(json.asObject ?? [:])
                entries[id] = entries[id].map { newest($0, entry) } ?? entry
            }
            let fields = list.filter { !isEntry($0.value) }
            if !entries.isEmpty { profile[name] = entries }
            if !fields.isEmpty { unknown[name] = .object(fields) }
        }
        return (profile, unknown)
    }

    private static func readEntry(_ json: [String: JSONValue]) throws -> SyncEntry {
        var others = json
        guard case .whole(let changedAt)? = others.removeValue(forKey: "changedAt"), (0...EntryChange.latest).contains(changedAt),
              case .text(let changedBy)? = others.removeValue(forKey: "changedBy") else { throw ReadError.broken }
        switch others.removeValue(forKey: "value") {
        case .object(let value)?:
            return SyncEntry(changedAt: changedAt, changedBy: changedBy, value: value, others: others)
        case nil, .null?:
            // A deletion is kept for ever, so it stays small
            return SyncEntry(changedAt: changedAt, changedBy: changedBy)
        default:
            throw ReadError.broken
        }
    }

    /// Random ids can be written in small letters. The library id behind the id of a collection stays as it is.
    private static func fileId(_ id: String, in list: String) -> String {
        switch list {
        case SyncList.history, SyncList.collections, SyncList.ownRows:
            id.uppercased()
        case SyncList.collectionShows:
            id.prefix { $0 != "/" }.uppercased() + id.drop { $0 != "/" }
        default:
            id
        }
    }

    func data() throws -> Data {
        var file = others
        file["format"] = .text(Self.format)
        file["version"] = .whole(Self.version)
        var profilesJSON = others["profiles"]?.asObject ?? [:]
        for (id, lists) in profiles {
            var profileJSON = profilesJSON[id]?.asObject ?? [:]
            for (name, entries) in lists {
                let fields = profileJSON[name]?.asObject ?? [:]
                profileJSON[name] = .object(fields.merging(entries.mapValues(\.json)) { $1 })
            }
            profilesJSON[id] = .object(profileJSON)
        }
        file["profiles"] = .object(profilesJSON)

        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        return try encoder.encode(JSONValue.object(file))
    }
}

private nonisolated extension SyncEntry {
    var json: JSONValue {
        var json = others
        json["changedAt"] = .whole(changedAt)
        json["changedBy"] = .text(changedBy)
        json["value"] = value.map(JSONValue.object)
        return .object(json)
    }
}

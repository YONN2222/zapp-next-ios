import Foundation

/// The show of a collection. The position is its place in the order by hand, the lowest is first.
nonisolated struct CollectionShow: Sendable {
    let collectionId: String
    let title: SavedTitle
    let position: Int

    /// The same as `ShowCollection.entryId`.
    var entryId: String { "\(collectionId)/\(title.id)" }
}

nonisolated extension SyncFile {
    /// Prepares the changes of this device for the merge: an entry that replaces an older one of the file only changes
    /// the fields that are different here. Everything a newer app has added to it stays.
    func keepingUnknownFields(of file: SyncFile) -> SyncFile {
        var result = self
        for (profileId, lists) in profiles {
            for (list, entries) in lists {
                for (id, entry) in entries {
                    guard let old = file.profiles[profileId]?[list]?[id], !entry.isSameChange(as: old), newest(old, entry) == entry,
                          let oldValue = old.value, let value = entry.value else { continue }
                    var changed = entry
                    changed.value = SyncValues.changeFields(
                        of: oldValue,
                        understood: SyncValues.understood(oldValue, in: list) ?? [:],
                        new: SyncValues.understood(value, in: list) ?? value
                    )
                    changed.others = old.others
                    result.profiles[profileId]?[list]?[id] = changed
                }
            }
        }
        return result
    }
}

/// The values of the entries. They look like in the backup file.
nonisolated enum SyncValues {
    /// Changes in the value of the file only what is different between the last two.
    static func changeFields(
        of old: [String: JSONValue], understood: [String: JSONValue], new: [String: JSONValue]
    ) -> [String: JSONValue] {
        var result = old
        for key in understood.keys where new[key] == nil { result[key] = nil }
        for (key, value) in new {
            if let object = value.asObject, let oldObject = result[key]?.asObject {
                result[key] = .object(changeFields(of: oldObject, understood: understood[key]?.asObject ?? [:], new: object))
            } else if value != understood[key] {
                result[key] = value
            }
        }
        return result
    }

    /// The value as this app would write it after reading it. Nil if this version can not read it.
    static func understood(_ value: [String: JSONValue], in list: String) -> [String: JSONValue]? {
        switch list {
        case SyncList.profile:
            return profile(
                name: value["name"]?.asText ?? "", picture: value["picture"]?.asText ?? "", isKids: value["isKids"]?.asFlag == true
            )
        case SyncList.saved:
            return rewritten(value, as: SavedTitle.self)
        case SyncList.progress:
            return rewritten(value, as: BackupProgress.self)
        case SyncList.history:
            return rewritten(value, as: HistoryEntry.self)
        case SyncList.followed:
            return rewritten(value["item"]?.asObject ?? [:], as: CatalogItem.self).map { ["item": .object($0)] }
        case SyncList.collections:
            guard var collection = rewritten(value, as: ShowCollection.self) else { return nil }
            collection["shows"] = .list([])
            return collection
        case SyncList.collectionShows:
            guard var show = rewritten(value, as: SavedTitle.self) else { return nil }
            show["position"] = .whole(position(in: value))
            return show
        case SyncList.ownRows:
            return ownRow(value)
        default:
            return nil
        }
    }

    static func profile(name: String, picture: String, isKids: Bool) -> [String: JSONValue] {
        ["name": .text(name), "picture": .text(picture), "isKids": .flag(isKids)]
    }

    static func position(in value: [String: JSONValue]) -> Int {
        guard case .whole(let position)? = value["position"] else { return 0 }
        // Android has no larger numbers, and a damaged one must not end the app when somebody moves a show
        return Int(Int32(clamping: position))
    }

    private static func rewritten<Value: Codable>(_ value: [String: JSONValue], as type: Value.Type) -> [String: JSONValue]? {
        try? JSONValue(encoding: JSONValue.object(value).decoded(as: type)).asObject
    }

    /// An own row keeps everything it was read with, so here only the fields of this app are picked.
    private static func ownRow(_ value: [String: JSONValue]) -> [String: JSONValue] {
        var row = value.filter { ["id", "name", "collectionId"].contains($0.key) }
        guard let search = value["search"]?.asObject else { return row }
        var limits = (search["limits"]?.asObject ?? [:]).filter { ["sources", "minMinutes", "maxMinutes"].contains($0.key) }
        if case .list(let list)? = limits["sources"] {
            // A row of the classic mode has no tab and names channels, which can be any
            let isKnown = { (source: String) in search["tab"]?.asText == nil || Broadcaster(rawValue: source) != nil }
            limits["sources"] = .list(list.compactMap(\.asText).filter(isKnown).sorted().map(JSONValue.text))
        }
        var known = search.filter { ["query", "order", "tab"].contains($0.key) }
        known["limits"] = .object(limits)
        row["search"] = .object(known)
        return row
    }

    /// Nobody knows for which age these videos are, so no kids profile gets them. The same rule as for the backup.
    static func isFromClassicSearch(_ value: [String: JSONValue], in list: String) -> Bool {
        func isInCatalog(_ showId: JSONValue?) -> Bool {
            showId?.asText.flatMap { CatalogItem.parse(libraryId: $0) } != nil
        }
        return switch list {
        case SyncList.saved, SyncList.collectionShows: value["item"] == nil
        case SyncList.progress: !isInCatalog(value["show"]?.asObject?["id"])
        case SyncList.history: !isInCatalog(value["showId"])
        case SyncList.ownRows: value["search"]?.asObject.map { $0["tab"]?.asText == nil } ?? false
        default: false
        }
    }
}

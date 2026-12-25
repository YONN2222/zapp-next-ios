import Foundation

/// When something was changed or deleted, and by which device.
nonisolated struct EntryChange: Codable, Equatable, Sendable {
    /// The year 2100. The synced file holds no later time.
    static let latest = 4_102_444_800_000

    /// In milliseconds since 1970.
    let changedAt: Int
    /// Id of the device in the synced file. Nil for a change of this device that is not in the file yet.
    var changedBy: String?
    var isDeleted = false

    /// Always later than this one, even if the clock was wrong.
    func next(isDeleted: Bool = false, now: Date = Date()) -> EntryChange {
        EntryChange(changedAt: min(max(now.syncTime, changedAt + 1), Self.latest), isDeleted: isDeleted)
    }
}

nonisolated extension Date {
    var syncTime: Int {
        Int(min(max(timeIntervalSince1970 * 1000, 0), Double(EntryChange.latest)))
    }
}

/// The changes of one list of a profile, by the ids of its entries. The store of the list notes all of them at the one
/// place where it saves the list.
@MainActor
final class ListChanges {
    private(set) lazy var all: [String: EntryChange] = storage.loadJSON(forKey: key) ?? [:]
    private let storage: any ListStorage
    private let key: String

    init(_ list: String, storage: any ListStorage) {
        self.storage = storage
        key = "syncChanges_" + list
    }

    /// Something is not in the synced file yet.
    var hasNew: Bool { all.values.contains { $0.changedBy == nil } }

    func note<Value: Equatable>(from old: [String: Value], to new: [String: Value], now: Date = Date()) {
        let changedIds = Set(old.keys).union(new.keys).filter { old[$0] != new[$0] }
        guard !changedIds.isEmpty else { return }
        var changes = all
        for id in changedIds {
            changes[id] = (changes[id] ?? EntryChange(changedAt: 0)).next(isDeleted: new[id] == nil, now: now)
        }
        save(changes)
    }

    /// Changes of other devices keep their own time.
    func bring(_ others: [String: EntryChange]) {
        save(all.merging(others) { $1 })
    }

    func forget(where isForgotten: (String, EntryChange) -> Bool) {
        save(all.filter { !isForgotten($0.key, $0.value) })
    }

    func forgetDeletions() {
        forget { $1.isDeleted }
    }

    // Writes the changes of the whole list at once, use a database together with the history
    private func save(_ changes: [String: EntryChange]) {
        guard changes != all else { return }
        all = changes
        storage.saveJSON(changes, forKey: key)
    }
}

nonisolated extension Sequence {
    /// The first one counts if an id is there twice.
    func keyed(by id: (Element) -> String) -> [String: Element] {
        Dictionary(map { (id($0), $0) }) { first, _ in first }
    }
}

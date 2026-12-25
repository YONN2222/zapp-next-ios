import Combine
import Foundation
import OSLog

/// What a profile has watched and for how long. Only leaves the device if the user syncs it with the own cloud.
@MainActor
final class HistoryStore: ObservableObject {
    /// The one of the active profile. Never keep it, the profile can change.
    static var shared: HistoryStore { ProfileStore.shared.session.history }

    private static let minimumSeconds: Double = 30
    /// Going on with the same show within this time is still the same playing.
    private static let longestBreak: TimeInterval = 30 * 60
    /// Reports that are further apart were interrupted by a pause.
    private static let longestStep: TimeInterval = 2

    /// Last one first.
    private(set) var entries: [HistoryEntry] {
        get { loaded ?? keep(Self.read(file)) }
        set {
            objectWillChange.send()
            loaded = newValue
        }
    }

    let changes: ListChanges
    /// Nil until somebody needs them, a long history takes a moment.
    private var loaded: [HistoryEntry]?
    /// What the file will hold after the next change, see `prepare`.
    private var prepared: (entries: [HistoryEntry], data: Data)?
    private nonisolated static let logger = Logger(subsystem: "com.yonn2222.Zapp", category: "HistoryStore")
    private let settings: AppSettings
    private let storage: any ListStorage
    private let file: URL
    private let runningKey = "historyRunning"
    private var running: HistoryEntry?
    private var lastReport: Date?

    init(settings: AppSettings, storage: any ListStorage, folder: URL) {
        self.settings = settings
        self.storage = storage
        changes = ListChanges(SyncList.history, storage: storage)
        file = folder.appending(path: "history.json")
    }

    /// Reads the file away from the main actor, for everybody who can wait.
    func load() async throws {
        guard loaded == nil else { return }
        let entries = try await awayFromMainActor { [file] in Self.read(file) }
        // Somebody else can have needed and changed them meanwhile
        if loaded == nil { _ = keep(entries) }
    }

    /// The file does not know the newest entry until the next one starts.
    private func keep(_ inFile: [HistoryEntry]) -> [HistoryEntry] {
        let last: HistoryEntry? = storage.loadJSON(forKey: runningKey)
        let entries = [last].compactMap { $0 } + inFile.filter { $0.id != last?.id }
        let plausible = entries.filter(\.isPlausible)
        loaded = plausible
        return plausible
    }

    /// What can not be read is kept beside it, because the next entry writes over the file.
    private nonisolated static func read(_ file: URL) -> [HistoryEntry] {
        guard let data = try? Data(contentsOf: file) else { return [] }
        do {
            return try JSONDecoder.withDates.decode([HistoryEntry].self, from: data)
        } catch {
            logger.error("Could not read the history: \(String(describing: error))")
            try? data.write(to: file.appendingPathExtension("unreadable"))
            return []
        }
    }

    /// The player calls this again and again while the picture moves, at least every two seconds.
    func playing(_ show: MediathekShow, position: TimeInterval, duration: TimeInterval, now: Date = Date()) {
        guard settings.remembersHistory, duration > 0 else { return }
        var entry = currentEntry(of: show, now: now)
        let step = lastReport.map { now.timeIntervalSince($0) } ?? 0
        if (0...Self.longestStep).contains(step) { entry.playedSeconds += step }
        entry.end = now
        entry.length = duration
        entry.share = min(1, max(entry.share, position / duration))
        running = entry
        lastReport = now
    }

    /// The entry to go on with, or a new one.
    private func currentEntry(of show: MediathekShow, now: Date) -> HistoryEntry {
        if let last = running ?? entries.first, last.showId == show.id, now.timeIntervalSince(last.end) <= Self.longestBreak {
            return last
        }
        save()
        writeFile()
        lastReport = nil
        return HistoryEntry(show: show, start: now)
    }

    /// The player calls this whenever it saves the position.
    func save() {
        guard let running, running.playedSeconds >= Self.minimumSeconds else { return }
        let old = entries.filter { $0.id == running.id }
        changes.note(from: old.keyed(by: \.id.uuidString), to: [running.id.uuidString: running])
        entries = [running] + entries.filter { $0.id != running.id }
        storage.saveJSON(running, forKey: runningKey)
    }

    /// What plays now starts a new entry, so a removed one does not come back.
    func remove(_ ids: Set<HistoryEntry.ID>) {
        if let running, ids.contains(running.id) { self.running = nil }
        change(entries.filter { !ids.contains($0.id) })
    }

    func removeAll() {
        running = nil
        change([])
    }

    /// Adds entries of a backup, the known ones stay as they are.
    func add(_ others: [HistoryEntry]) {
        save()
        var known = Set(entries.map(\.id))
        change((entries + others.filter { known.insert($0.id).inserted }).sorted { $0.start > $1.start })
    }

    /// What other devices have played and removed. The caller notes when they have done it.
    func bring(_ others: [HistoryEntry], removing ids: Set<String>) {
        if let running, ids.contains(running.id.uuidString) { self.running = nil }
        replace(Self.join(entries, others, removing: ids))
    }

    /// Does the slow part of `bring` away from the main actor. If something changes until then, it is done again there.
    func prepare(_ others: [HistoryEntry], removing ids: Set<String>) async throws {
        try await load()
        prepared = try await awayFromMainActor { [entries] in
            let joined = Self.join(entries, others, removing: ids)
            return (joined, try JSONEncoder.withDates.encode(joined))
        }
    }

    private nonisolated static func join(
        _ entries: [HistoryEntry], _ others: [HistoryEntry], removing ids: Set<String>
    ) -> [HistoryEntry] {
        let replaced = ids.union(others.map(\.id.uuidString))
        return (entries.filter { !replaced.contains($0.id.uuidString) } + others).sorted { $0.start > $1.start }
    }

    private func change(_ entries: [HistoryEntry]) {
        changes.note(from: self.entries.keyed(by: \.id.uuidString), to: entries.keyed(by: \.id.uuidString))
        replace(entries)
    }

    private func replace(_ entries: [HistoryEntry]) {
        self.entries = entries
        storage.removeObject(forKey: runningKey)
        writeFile()
    }

    // Writes everything at once, use a database when somebody has far more than 10000 entries
    private func writeFile() {
        defer { prepared = nil }
        do {
            let data = if let prepared, prepared.entries == entries { prepared.data } else { try JSONEncoder.withDates.encode(entries) }
            try data.write(to: file, options: .atomic)
        } catch {
            Self.logger.error("Could not save the history: \(String(describing: error))")
        }
    }
}

/// Dates as text in whole seconds, "2026-12-24T20:15:00Z", as in the files that both apps read.
nonisolated extension JSONEncoder {
    static var withDates: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = .sortedKeys
        return encoder
    }
}

nonisolated extension JSONDecoder {
    static var withDates: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            guard let date = try? Date(container.decode(String.self), strategy: .iso8601) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "This is no date.")
            }
            // Some apps write 1970 or the year 9999 if they do not know it
            return min(max(date, Date(timeIntervalSince1970: 0)), Date(timeIntervalSince1970: Double(EntryChange.latest / 1000)))
        }
        return decoder
    }
}

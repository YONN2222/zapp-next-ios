import Combine
import Foundation

/// The last searches of a profile.
@MainActor
final class SearchHistoryStore: ObservableObject {
    /// Last one first.
    @Published private(set) var entries: [String]

    private let storage: any ListStorage
    private let key = "mediathekSearchHistory"
    private let maximumEntries = 10

    init(storage: any ListStorage) {
        self.storage = storage
        entries = storage.loadJSON(forKey: key) ?? []
    }

    func record(_ query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        save([trimmed] + entries.filter { $0.caseInsensitiveCompare(trimmed) != .orderedSame })
    }

    func remove(_ query: String) {
        save(entries.filter { $0 != query })
    }

    func clear() {
        save([])
    }

    private func save(_ entries: [String]) {
        self.entries = Array(entries.prefix(maximumEntries))
        storage.saveJSON(self.entries, forKey: key)
    }
}

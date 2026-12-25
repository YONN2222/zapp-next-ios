import Foundation
import OSLog

/// Answers of the broadcasters that are asked for only once a day, also over a restart.
actor DailyItemCache {
    private nonisolated struct Answer: Codable, Sendable {
        let items: [CatalogItem]
        let askedAt: Date
    }

    /// What other broadcasters have under a title.
    static let offers = DailyItemCache(file: .cachesDirectory.appending(path: "offers.json"))

    private let file: URL
    private let now: @Sendable () -> Date
    private let lifetime: TimeInterval = 24 * 3600
    private var answers: [String: Answer]?

    init(file: URL, now: @escaping @Sendable () -> Date = { Date() }) {
        self.file = file
        self.now = now
    }

    /// Nil if the broadcaster has to be asked.
    func items(for key: String) -> [CatalogItem]? {
        current()[key]?.items
    }

    func save(_ items: [CatalogItem], for key: String) {
        var answers = current()
        answers[key] = Answer(items: items, askedAt: now())
        self.answers = answers
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(answers).write(to: file, options: .atomic)
        } catch {
            let logger = Logger(subsystem: "com.yonn2222.Zapp", category: "DailyItemCache")
            logger.error("Could not save \(self.file.lastPathComponent): \(String(describing: error))")
        }
    }

    private func current() -> [String: Answer] {
        let known = answers ?? (try? JSONDecoder().decode([String: Answer].self, from: Data(contentsOf: file))) ?? [:]
        let now = now()
        let fresh = known.filter { (0..<lifetime).contains(now.timeIntervalSince($0.value.askedAt)) }
        answers = fresh
        return fresh
    }
}

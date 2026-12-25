import Foundation
import OSLog

/// Rows as a source has delivered them, and when.
nonisolated struct StoredRows: Codable, Sendable {
    let rows: [CatalogRow]
    let loadedAt: Date
    /// The groups that were asked for. Nil means all.
    var groups: Set<String>?

    func contains(_ wanted: Set<String>?) -> Bool {
        guard let groups else { return true }
        return wanted.map(groups.isSuperset) ?? false
    }
}

/// Keeps the last start page of every source on disk, so there is content as soon as the app opens.
/// An actor, so the files are read and written one after another and never on the main thread.
actor HomeRowsStore {
    nonisolated let directory: URL
    private let appVersion: String

    init(directory: URL, appVersion: String = Bundle.main.versionAndBuild) {
        self.directory = directory
        self.appVersion = appVersion
    }

    static let standard = HomeRowsStore(directory: .cachesDirectory.appending(path: "Catalog"))

    func load(_ page: CatalogPage, from source: Broadcaster) -> StoredRows? {
        guard let data = try? Data(contentsOf: fileURL(page, source)) else { return nil }
        return try? JSONDecoder().decode(StoredRows.self, from: data)
    }

    func save(_ rows: StoredRows, of page: CatalogPage, from source: Broadcaster) {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try JSONEncoder().encode(rows).write(to: fileURL(page, source), options: .atomic)
        } catch {
            let logger = Logger(subsystem: "com.yonn2222.Zapp", category: "HomeRowsStore")
            logger.error("Could not save home rows of \(source.rawValue): \(String(describing: error))")
        }
    }

    func totalBytes() -> Int {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return files.compactMap { try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize }.reduce(0, +)
    }

    func removeAll() throws {
        guard FileManager.default.fileExists(atPath: directory.path) else { return }
        try FileManager.default.removeItem(at: directory)
    }

    /// Version and build are part of the name because the format can change with every release.
    nonisolated func fileURL(_ page: CatalogPage, _ source: Broadcaster) -> URL {
        directory.appending(path: "\(page.rawValue)-\(source.rawValue)-\(appVersion).json")
    }
}

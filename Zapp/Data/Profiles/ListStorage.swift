import Foundation
import OSLog

/// Where a store keeps what the user has watched, saved and searched.
protocol ListStorage {
    /// Nil if nothing is stored or it can not be read. Then a copy is kept, because the next change writes over it.
    func loadJSON<Value: Decodable>(forKey key: String) -> Value?
    func saveJSON(_ value: some Encodable, forKey key: String)
    func removeObject(forKey key: String)
}

extension UserDefaults: ListStorage {}

/// One file per list. The folder of a profile is not part of the backup in the cloud, its settings are.
struct FolderStorage: ListStorage {
    private static let logger = Logger(subsystem: "com.yonn2222.Zapp", category: "FolderStorage")

    let folder: URL

    func loadJSON<Value: Decodable>(forKey key: String) -> Value? {
        guard let data = try? Data(contentsOf: file(key)) else { return nil }
        do {
            return try JSONDecoder().decode(Value.self, from: data)
        } catch {
            Self.logger.error("Could not read \(key): \(String(describing: error))")
            write(data, to: file(key).appendingPathExtension("unreadable"))
            return nil
        }
    }

    func saveJSON(_ value: some Encodable, forKey key: String) {
        do {
            write(try JSONEncoder().encode(value), to: file(key))
        } catch {
            Self.logger.error("Could not save \(key): \(String(describing: error))")
        }
    }

    func removeObject(forKey key: String) {
        try? FileManager.default.removeItem(at: file(key))
    }

    func hasFile(_ key: String) -> Bool { FileManager.default.fileExists(atPath: file(key).path) }

    private func file(_ key: String) -> URL { folder.appending(path: key + ".json") }

    private func write(_ data: Data, to file: URL) {
        do {
            try data.write(to: file, options: .atomic)
        } catch {
            Self.logger.error("Could not write \(file.lastPathComponent): \(String(describing: error))")
        }
    }
}

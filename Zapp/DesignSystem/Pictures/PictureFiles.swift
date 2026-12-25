import CryptoKit
import Foundation

/// Files of pictures in one folder. When they need more room than allowed, those not used for the longest time go.
/// An actor, so the folder is only changed by one at a time and never on the main thread.
actor PictureFiles {
    private let directory: URL
    private let maximumBytes: Int
    private var knownBytes: Int?

    init(directory: URL, maximumBytes: Int) {
        self.directory = directory
        self.maximumBytes = maximumBytes
    }

    func data(for name: String) -> Data? {
        var file = file(for: name)
        guard let data = try? Data(contentsOf: file) else { return nil }
        // The date says when it was last used
        var values = URLResourceValues()
        values.contentModificationDate = Date()
        try? file.setResourceValues(values)
        return data
    }

    func save(_ data: Data, for name: String) throws {
        let bytesBefore = totalBytes()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: file(for: name), options: .atomic)
        knownBytes = bytesBefore + data.count
        if totalBytes() > maximumBytes { removeOldest() }
    }

    func totalBytes() -> Int {
        let bytes = knownBytes ?? files().map(\.bytes).reduce(0, +)
        knownBytes = bytes
        return bytes
    }

    func removeAll() throws {
        knownBytes = nil
        guard FileManager.default.fileExists(atPath: directory.path) else { return }
        try FileManager.default.removeItem(at: directory)
    }

    /// Makes a little more room than needed, so not every new picture has to look through the folder.
    private func removeOldest() {
        let files = files().sorted { $0.lastUsed < $1.lastUsed }
        var bytes = files.map(\.bytes).reduce(0, +)
        for file in files where bytes > maximumBytes / 10 * 9 {
            guard (try? FileManager.default.removeItem(at: file.url)) != nil else { continue }
            bytes -= file.bytes
        }
        knownBytes = bytes
    }

    private func files() -> [(url: URL, bytes: Int, lastUsed: Date)] {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]
        let urls = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys))) ?? []
        return urls.compactMap { url in
            guard let values = try? url.resourceValues(forKeys: keys) else { return nil }
            return (url, values.fileSize ?? 0, values.contentModificationDate ?? .distantPast)
        }
    }

    /// Addresses contain characters that are not allowed in file names.
    private func file(for name: String) -> URL {
        let hash = SHA256.hash(data: Data(name.utf8)).map { String(format: "%02x", $0) }.joined()
        return directory.appending(path: hash)
    }
}

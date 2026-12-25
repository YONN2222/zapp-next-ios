import Foundation
import Testing
@testable import Zapp

@MainActor
struct ContentCacheTests {
    private let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)

    @Test func sizeCountsPicturesAndRowsUntilTheyAreCleared() async throws {
        let files = PictureFiles(directory: folder.appending(path: "Pictures"), maximumBytes: 10_000)
        let homeRows = HomeRowsStore(directory: folder.appending(path: "Catalog"))
        let program = ProgramStore(client: .live, directory: folder.appending(path: "Program"))
        let cache = ContentCache(pictures: PictureLoader(client: .live, files: files), homeRows: homeRows, program: program)
        #expect(await cache.totalBytes() == 0)

        try await files.save(Data(count: 500), for: "cover")
        await homeRows.save(StoredRows(rows: [CatalogRow(id: "a", title: "a", items: [])], loadedAt: .now), of: .home, from: .ard)
        #expect(await cache.totalBytes() > 500)

        try await cache.clear()
        #expect(await cache.totalBytes() == 0)
        #expect(await homeRows.load(.home, from: .ard) == nil)

        // Works on afterwards
        try await files.save(Data(count: 500), for: "cover")
        #expect(await cache.totalBytes() == 500)
    }

    /// Every version starts with build 1 again.
    @Test func rowsOfAnotherVersionAreNotReadAndClearedToo() async throws {
        let old = HomeRowsStore(directory: folder, appVersion: "2.0.0 1")
        let new = HomeRowsStore(directory: folder, appVersion: "2.1.0 1")
        await old.save(StoredRows(rows: [CatalogRow(id: "a", title: "a", items: [])], loadedAt: .now), of: .home, from: .ard)
        #expect(await old.load(.home, from: .ard) != nil)
        #expect(await new.load(.home, from: .ard) == nil)

        try await new.removeAll()
        #expect(await old.load(.home, from: .ard) == nil)
    }

    /// The real cache of the app next to real data of the user.
    @Test func clearingKeepsDownloadsProgressListAndSettings() async throws {
        let key = UUID().uuidString
        let files = [URL.documentsDirectory, DownloadThumbnailStore.directory, .applicationSupportDirectory].map { $0.appending(path: key) }
        for file in files {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("video".utf8).write(to: file)
        }
        UserDefaults.standard.set("kept", forKey: key)
        defer {
            files.forEach { try? FileManager.default.removeItem(at: $0) }
            UserDefaults.standard.removeObject(forKey: key)
        }

        try await ContentCache.standard.clear()

        #expect(files.allSatisfy { FileManager.default.fileExists(atPath: $0.path) })
        #expect(UserDefaults.standard.string(forKey: key) == "kept")
    }
}

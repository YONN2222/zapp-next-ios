import Foundation

/// Everything that can be loaded again from the internet: pictures, the last rows of home and the programme.
/// Downloads, progress, saved shows and settings are kept elsewhere, clearing never touches them.
nonisolated struct ContentCache: Sendable {
    static let standard = ContentCache(pictures: .shared, homeRows: .standard)

    let pictures: PictureLoader
    let homeRows: HomeRowsStore
    var program = ProgramStore.standard

    func totalBytes() async -> Int {
        await pictures.bytesOnDisk() + homeRows.totalBytes() + program.totalBytes()
    }

    func clear() async throws {
        try await pictures.removeAll()
        try await homeRows.removeAll()
        try await program.removeAll()
    }
}

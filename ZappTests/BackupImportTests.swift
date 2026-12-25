import Foundation
import Testing
@testable import Zapp

@MainActor
struct BackupImportTests {
    private let device = UserDefaults(suiteName: UUID().uuidString)!
    private let store: ProfileStore

    init() {
        store = ProfileStore(
            device: device, downloads: DownloadStore(defaults: device), firstId: UUID().uuidString,
            oldFolder: URL.temporaryDirectory.appending(path: UUID().uuidString), kidsPin: .inMemory()
        )
    }

    @Test func aSecondTapAddsNoSecondProfile() throws {
        defer { store.profiles.forEach { ProfileStorage(profileId: $0.id).delete() } }
        let file = try BackupFile(data: Fixture.data("backup"))
        #expect(store.kidsPin.set("1234"))
        let backupImport = BackupImport()

        backupImport.load(file, into: store)
        backupImport.load(file, into: store)

        #expect(store.profiles.map(\.name).dropFirst() == ["Lea", "Mini"])
    }

    @Test(arguments: [(BackupImport.maximumBytes, false), (BackupImport.maximumBytes + 1, true)])
    func aFileAboveTheLimitIsNotRead(bytes: Int, isRefused: Bool) throws {
        let url = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        // A valid file, filled up with spaces to the size
        var data = try Fixture.data("backup")
        data.append(Data(repeating: UInt8(ascii: " "), count: bytes - data.count))
        try data.write(to: url)

        if isRefused {
            #expect(throws: BackupFile.ReadError.broken) { try BackupImport.read(url) }
        } else {
            #expect(throws: Never.self) { try BackupImport.read(url) }
        }
    }
}

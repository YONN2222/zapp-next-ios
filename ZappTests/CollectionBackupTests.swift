import Foundation
import Testing
@testable import Zapp

@MainActor
struct CollectionBackupTests {
    private let device = UserDefaults(suiteName: UUID().uuidString)!
    private let store: ProfileStore

    init() {
        store = ProfileStore(
            device: device, downloads: DownloadStore(defaults: device), firstId: UUID().uuidString,
            oldFolder: URL.temporaryDirectory.appending(path: UUID().uuidString), kidsPin: .inMemory()
        )
    }

    private func cleanUp() {
        store.profiles.forEach { ProfileStorage(profileId: $0.id).delete() }
    }

    @Test func profilesDoNotSeeTheCollectionsOfEachOther() throws {
        defer { cleanUp() }
        let other = try #require(store.create(name: "Lea", picture: "red"))
        store.session.collections.create(name: "Urlaub")

        #expect(store.session(of: other).collections.collections.isEmpty)
        #expect(store.makeBackup(of: other.id).profiles[0].collections == nil)
        #expect(store.makeBackup(of: store.active.id).profiles[0].collections?.map(\.name) == ["Urlaub"])
    }

    @Test func oldFileWithoutCollectionsIsReadAndChangesNone() throws {
        defer { cleanUp() }
        #expect(store.kidsPin.set("1234"))
        var object = try #require(try JSONSerialization.jsonObject(with: Fixture.data("backup")) as? [String: Any])
        object["profiles"] = (object["profiles"] as? [[String: Any]])?.map { $0.filter { $0.key != "collections" } }
        let file = try BackupFile(data: JSONSerialization.data(withJSONObject: object))

        try store.apply(store.changes(by: file), of: file)

        #expect(file.profiles.allSatisfy { $0.collections == nil })
        #expect(store.profiles.allSatisfy { store.session(of: $0).collections.collections.isEmpty })
    }

    @Test func importingTwiceAddsOnlyWhatIsMissing() throws {
        defer { cleanUp() }
        #expect(store.kidsPin.set("1234"))
        let file = try BackupFile(data: Fixture.data("backup"))
        try store.apply(store.changes(by: file), of: file)
        let lea = store.session(of: store.profiles[1])
        let id = try #require(lea.collections.collections.first).id
        lea.collections.toggle(SavedTitle(show: TestShow.make(id: "own")), in: id)

        try store.apply(store.changes(by: file), of: file)

        #expect(lea.collections.collections.count == 1)
        #expect(lea.collections.collection(id)?.shows.map(\.id) == ["own", "ard:tatort", "x1"])
        #expect(lea.collections.collection(id)?.sortOrder == .manual)
    }
}

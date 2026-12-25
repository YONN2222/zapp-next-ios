import Foundation
import Testing
@testable import Zapp

/// Every store has to notice by itself what was changed and deleted.
@MainActor
struct ListChangesTests {
    private let device = TestDevice(FakeCloud())
    private var session: ProfileSession { device.session }

    /// As if everything was synced with another device.
    private func markAsSent() {
        for changes in session.changes.values {
            changes.bring(changes.all.mapValues { EntryChange(changedAt: $0.changedAt, changedBy: "tv", isDeleted: $0.isDeleted) })
        }
    }

    private func unsent(_ changes: ListChanges) -> Set<String> {
        Set(changes.all.filter { $0.value.changedBy == nil }.keys)
    }

    @Test func everyChangeIsLaterThanTheOneBeforeAlsoWithAWrongClock() async throws {
        defer { device.cleanUp() }
        let changes = session.savedItems.changes
        await device.toggle("a")
        let added = try #require(changes.all["ard:a"])
        #expect(abs(added.changedAt - Date().syncTime) < 60_000)
        // As if the clock of another device was years ahead
        changes.bring(["ard:a": EntryChange(changedAt: 3_000_000_000_000, changedBy: "tv")])

        session.savedItems.remove("ard:a")
        #expect(changes.all["ard:a"] == EntryChange(changedAt: 3_000_000_000_001, isDeleted: true))
        await device.toggle("a")
        #expect(changes.all["ard:a"] == EntryChange(changedAt: 3_000_000_000_002))
        // It survives a restart
        let restarted = SavedItemStore(storage: ProfileStorage(profileId: session.profileId).lists)
        #expect(restarted.changes.all == changes.all)
    }

    @Test func allListsKnowWhatWasChangedAndDeleted() throws {
        defer { device.cleanUp() }
        let history = HistoryEntry(show: TestShow.make(id: "ard:1"), start: .now)
        session.history.add([history])
        session.following.follow(series("a"))
        session.library.add([BackupProgress(show: TestShow.make(id: "ard:1"), position: 5, duration: 100, playedAt: .now)])
        let collection = try #require(session.collections.create(name: "Urlaub"))
        session.collections.toggle(SavedTitle(item: series("a")), in: collection.id)
        session.ownRows.toggle(collection)
        let rowId = try #require(session.ownRows.rows.first).id.uuidString
        let id = collection.id.uuidString
        let expected = [
            SyncList.history: [history.id.uuidString], SyncList.followed: ["ard:a"], SyncList.progress: ["ard:1"],
            SyncList.collections: [id], SyncList.collectionShows: ["\(id)/ard:a"], SyncList.ownRows: [rowId], SyncList.saved: []
        ]
        for (list, changes) in session.changes { #expect(unsent(changes) == Set(expected[list] ?? ["?"]), Comment(rawValue: list)) }
        markAsSent()

        // The name of the row follows the one of the collection
        session.collections.rename(collection.id, to: "Ferien")
        #expect(unsent(session.collections.changes) == [id])
        #expect(unsent(session.ownRows.changes) == [rowId])
        #expect(unsent(session.collections.showChanges).isEmpty)
        session.collections.toggle(SavedTitle(item: series("a")), in: collection.id)
        session.history.removeAll()
        session.following.unfollow("ard:a")
        session.library.deleteAllContinueWatching()
        session.collections.delete(collection.id)

        for (list, changes) in session.changes where list != SyncList.saved {
            #expect(changes.all.values.allSatisfy { $0.isDeleted && $0.changedBy == nil }, Comment(rawValue: list))
        }
    }

    /// Whether an episode was seen belongs to this device, and a check must not look like a change of the user.
    @Test func whatBelongsToTheDeviceIsNoChange() {
        defer { device.cleanUp() }
        session.following.follow(series("a"))
        markAsSent()
        var checked = session.following.series[0]
        checked.knownIds = ["1"]
        checked.checkedAt = .now
        session.following.save(checked)
        session.history.save()
        session.settings.lastDestination = .live

        #expect(session.changes.values.allSatisfy { !$0.hasNew })
        #expect(!session.hasLocalData)
        session.settings.showsHero = false
        #expect(session.hasLocalData)
    }

    @Test func aMoveOnlyChangesWhatHasMoved() throws {
        defer { device.cleanUp() }
        let store = session.collections
        let id = try #require(store.create(name: "Urlaub")).id
        for name in ["c", "b", "a"] { store.toggle(SavedTitle(item: series(name)), in: id) }
        let before = store.positions
        markAsSent()

        store.move("ard:c", to: 0, in: id)
        #expect(unsent(store.showChanges) == ["\(id.uuidString)/ard:c"])
        #expect(store.positions.filter { before[$0.key] == $0.value }.count == 2)
        #expect(store.positions["\(id.uuidString)/ard:c"]! < before["\(id.uuidString)/ard:a"]!)
        // The same after a restart, and nothing is noted for it
        let restarted = ProfileSession(profile: device.first, downloads: .shared).collections
        #expect(restarted.positions == store.positions)
        #expect(restarted.showChanges.all == store.showChanges.all)
    }

    /// They only have no collection any more, and would be back with it.
    @Test func theShowsOfADeletedCollectionAreNotDeleted() throws {
        defer { device.cleanUp() }
        let store = session.collections
        let id = try #require(store.create(name: "Urlaub")).id
        for name in ["a", "b"] { store.toggle(SavedTitle(item: series(name)), in: id) }
        store.toggle(SavedTitle(item: series("b")), in: id)

        store.delete(id)

        #expect(store.changes.all[id.uuidString]?.isDeleted == true)
        #expect(Array(store.showChanges.all.keys) == ["\(id.uuidString)/ard:b"])
    }

    /// Android has no limit, so what is pushed out here must stay there.
    @Test func whatNoLongerFitsIsNotDeleted() {
        defer { device.cleanUp() }
        let library = session.library
        let episodes = (1...510).map { CatalogItem(id: "\($0)", source: .ard, kind: .video, title: "\($0)") }
        library.markWatched(Array(episodes.prefix(500)))
        markAsSent()

        library.markWatched(Array(episodes.suffix(10)))

        #expect(library.startedShows.count == 500)
        #expect(library.changes.all.values.allSatisfy { !$0.isDeleted })
        #expect(unsent(library.changes).count == 10)
    }

    @Test func rowsBeyondTheLimitAreNotDeletedByABackup() {
        defer { device.cleanUp() }
        let rows = (1...12).map { OwnRow(name: "\($0)", collectionId: UUID()) }
        session.ownRows.bring(rows, removing: [])
        markAsSent()

        session.ownRows.add([OwnRow(name: "Neu", collectionId: UUID())])

        #expect(session.ownRows.rows == rows)
        #expect(!session.ownRows.changes.hasNew)
    }
}

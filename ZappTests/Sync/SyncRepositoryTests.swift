import Foundation
import Testing
@testable import Zapp

/// Two devices of the same user with one file.
@MainActor
struct SyncRepositoryTests {
    private let cloud: FakeCloud
    private let phone: TestDevice
    private let tablet: TestDevice

    init() {
        cloud = FakeCloud()
        phone = TestDevice(cloud)
        tablet = TestDevice(cloud)
    }

    private func connectBoth() async throws {
        try await phone.connect()
        try await tablet.connect()
    }

    private func cleanUp() {
        phone.cleanUp()
        tablet.cleanUp()
    }

    private func file() throws -> SyncFile {
        try SyncFile(data: Data((cloud.text ?? "").utf8))
    }

    @Test func bothHaveEverythingAfterwardsAndThenNothingChangesAnyMore() async throws {
        defer { cleanUp() }
        await phone.toggle("tatort")
        await phone.watch("ard:1", position: 100)
        phone.session.following.follow(series("a"))
        var checked = phone.session.following.series[0]
        checked.knownIds = ["known"]
        phone.session.following.save(checked)
        let collection = try #require(phone.session.collections.create(name: "Urlaub"))
        for id in ["strand", "berge"] { phone.session.collections.toggle(SavedTitle(item: series(id)), in: collection.id) }
        phone.session.collections.sort(collection.id, by: .manual)
        phone.session.ownRows.toggle(collection)
        await tablet.toggle("polizeiruf")
        await tablet.watch("ard:2", position: 200)
        tablet.session.history.add([HistoryEntry(show: TestShow.make(id: "ard:2"), start: .now)])
        tablet.session.ownRows.add(.init(query: "krimi", limits: SearchLimits(), order: .newest, tab: .all), name: "Krimis")
        try await connectBoth()

        for device in [phone, tablet, phone] { #expect(await device.sync() == nil) }

        #expect(try await phone.content() == tablet.content())
        #expect(phone.savedIds == tablet.savedIds)
        #expect(Set(phone.savedIds) == ["ard:polizeiruf", "ard:tatort"])
        #expect(tablet.positions == ["ard:1": 100, "ard:2": 200])
        #expect(Set(phone.session.ownRows.rows.map(\.name)) == ["Urlaub", "Krimis"])
        #expect(tablet.session.collections.collections.first?.sortedShows.map(\.id) == ["ard:berge", "ard:strand"])
        #expect(phone.session.history.entries.count == 1)
        // The tablet still has to learn the episodes
        #expect(tablet.session.following.series.map(\.knownIds) == [nil])
        #expect(phone.session.following.series.map(\.knownIds) == [["known"]])

        let version = cloud.version
        for device in [phone, tablet, phone, tablet] { await device.sync() }
        #expect(cloud.version == version)
        for device in [phone, tablet] { #expect(await !device.repository.hasNewChanges()) }
    }

    @Test func withoutChangesTheFileIsNotLoadedAgain() async throws {
        defer { cleanUp() }
        try await connectBoth()
        await phone.toggle("a")
        await phone.sync()
        cloud.forgetRequests()

        #expect(await phone.sync() == nil)
        #expect(cloud.requests.map { $0.value(forHTTPHeaderField: "If-None-Match") } == ["\"1\""])
        // Something new here needs the file, and something new there arrives
        await phone.toggle("b")
        await phone.sync()
        #expect(cloud.requests.map(\.httpMethod) == ["GET", "GET", "PUT"])
        #expect(cloud.requests[1].value(forHTTPHeaderField: "If-None-Match") == nil)
        await tablet.sync()
        await tablet.toggle("c")
        await tablet.sync()
        await phone.sync()
        #expect(phone.savedIds == ["ard:c", "ard:b", "ard:a"])

        // A file that is gone comes back
        try await tablet.repository.disconnect(deletesFile: true)
        #expect(cloud.text == nil)
        #expect(tablet.state.account == nil && tablet.savedIds.count == 3)
        await phone.sync()
        #expect(cloud.text?.contains("ard:c") == true)
    }

    @Test func deletionsReachTheOtherDeviceAndTheLastChangeWins() async throws {
        defer { cleanUp() }
        try await connectBoth()
        for id in ["a", "b"] { await phone.toggle(id) }
        await phone.watch("ard:1", position: 100)
        await phone.sync()
        await tablet.sync()

        await tablet.toggle("a")
        tablet.session.library.removeContinueWatching(apiId: "ard:1")
        #expect(await tablet.repository.hasNewChanges())
        // Later than on the tablet, but synced before
        await phone.toggle("b")
        await phone.watch("ard:1", position: 300)
        for device in [phone, tablet, phone] { await device.sync() }

        #expect(phone.savedIds.isEmpty && tablet.savedIds.isEmpty)
        #expect(tablet.positions == ["ard:1": 300])
        await phone.toggle("a")
        for device in [phone, tablet] { await device.sync() }
        #expect(tablet.savedIds == ["ard:a"])
    }

    @Test func theFirstTimeNothingIsLostOnAnySide() async throws {
        defer { cleanUp() }
        // Both were on the tablet, "b" was deleted there without a connection
        for id in ["a", "b", "b"] { await tablet.toggle(id) }
        for id in ["a", "b"] { await phone.toggle(id) }
        try await phone.connect()
        await phone.sync()
        await phone.toggle("a")
        await phone.sync()

        // The phone has not sent "c" yet, and the tablet deletes it before it has joined
        await phone.toggle("c")
        try await tablet.connect()
        for id in ["c", "c"] { await tablet.toggle(id) }
        for device in [tablet, tablet, phone, tablet] { await device.sync() }

        for device in [phone, tablet] { #expect(Set(device.savedIds) == ["ard:a", "ard:b", "ard:c"]) }
    }

    @Test func anotherDeviceThatIsFasterIsNotOverwritten() async throws {
        defer { cleanUp() }
        try await connectBoth()
        await phone.toggle("a")
        await tablet.toggle("b")
        // Both have seen that there is no file
        cloud.beforeWrite = { [cloud, tablet] in
            cloud.beforeWrite = {}
            await tablet.sync()
        }

        #expect(await phone.sync() == nil)
        await tablet.sync()
        #expect(Set(phone.savedIds) == ["ard:a", "ard:b"])
        #expect(phone.savedIds == tablet.savedIds)
        #expect(try file().profiles.count == 1)

        // After three tries it gives up
        await phone.toggle("c")
        cloud.beforeWrite = { [cloud] in cloud.put(cloud.text ?? "") }
        cloud.forgetRequests()
        #expect(await phone.sync() == .busy)
        #expect(cloud.requests.filter { $0.httpMethod == "PUT" }.count == 3)
        #expect(await phone.repository.hasNewChanges())
    }

    @Test func whatTheUserChangesMeanwhileStays() async throws {
        defer { cleanUp() }
        try await connectBoth()
        await phone.toggle("a")
        await phone.sync()
        await tablet.toggle("b")
        cloud.beforeWrite = { [cloud, tablet] in
            cloud.beforeWrite = {}
            await tablet.toggle("b")
            await tablet.toggle("c")
        }

        await tablet.sync()

        #expect(Set(tablet.savedIds) == ["ard:a", "ard:c"])
        #expect(await tablet.repository.hasNewChanges())
        for device in [tablet, phone] { await device.sync() }
        // Also the deletion has reached the other one
        for device in [phone, tablet] { #expect(Set(device.savedIds) == ["ard:a", "ard:c"]) }
    }

    @Test(arguments: [
        ("", SyncProblem.broken), (#"{"format":"zapp-sync","version":1,"profiles":{"P":"#, .broken),
        (#"{"format":"zapp-backup","version":1,"profiles":[]}"#, .broken), (#"{"format":"zapp-sync","version":2,"profiles":{}}"#, .newer)
    ])
    func brokenForeignAndNewerFilesAreNeverOverwritten(text: String, problem: SyncProblem) async throws {
        defer { cleanUp() }
        try await phone.connect()
        await phone.toggle("a")
        cloud.put(text)

        #expect(await phone.sync() == problem)

        #expect(cloud.text == text)
        #expect(phone.savedIds == ["ard:a"])
    }

    @Test func whatThisVersionCanNotReadStaysInTheFile() async throws {
        defer { cleanUp() }
        try await phone.connect()
        await phone.toggle("a")
        await phone.sync()
        let date = #""savedAt":"2026-12-24T20:00:00Z""#
        let unknown = #""future:1":{"changedAt":7,"changedBy":"x","value":{"item":{"id":"1","source":"future","kind":"series","title":"Neu"},\#(date)}}"#
        let damaged = #""ard:x":{"changedAt":7,"changedBy":"x","value":{"item":[]}}"#
        let title = String(repeating: "x", count: 200_000)
        let huge = #""ard:h":{"changedAt":7,"changedBy":"x","value":{"item":{"id":"h","source":"ard","kind":"series","title":"\#(title)"},\#(date)}}"#
        let otherId = #""ard:y":{"changedAt":7,"changedBy":"x","value":{"item":{"id":"z","source":"ard","kind":"series","title":"Z"},\#(date)}}"#
        let saved = [unknown, damaged, huge, otherId].joined(separator: ",")
        cloud.replace(#""saved":{"#, with: #""playlists":{\#(unknown)},"saved":{\#(saved),"#)
        await phone.toggle("b")

        #expect(await phone.sync() == nil)

        #expect(phone.savedIds == ["ard:b", "ard:a"])
        let lists = try #require(try file().profiles.values.first)
        #expect(try Set(#require(lists["saved"]).keys) == ["future:1", "ard:x", "ard:h", "ard:y", "ard:a", "ard:b"])
        #expect(lists["playlists"]?["future:1"]?.value?["item"]?.asObject?["source"] == .text("future"))
    }

    @Test func aNewNameKeepsWhatANewerAppHasAdded() async throws {
        defer { cleanUp() }
        try await phone.connect()
        await phone.toggle("a")
        phone.profiles.update(phone.first.id, name: "Lea", picture: "king")
        await phone.sync()
        cloud.replace(#""name":"Lea""#, with: #""name":"Lea","color":"red""#)
        cloud.replace(#""version":1"#, with: #""version":1,"createdAt":5"#)

        phone.profiles.update(phone.first.id, name: "Lena", picture: "king")
        await phone.sync()

        for part in [#""name":"Lena""#, #""color":"red""#, #""createdAt":5"#] { #expect(cloud.text?.contains(part) == true) }
    }

    /// An entry of every list, checked with the same file on Android.
    @Test func theExampleFileIsReadCompletely() async throws {
        defer { cleanUp() }
        cloud.put(String(decoding: try Fixture.data("example"), as: UTF8.self))
        #expect(phone.profiles.kidsPin.set("4711"))
        try await phone.connect(onlyHere: [phone.first.id])

        #expect(await phone.sync() == nil)

        var content = try await phone.content()
        content[phone.first.name] = nil
        let expected = try file().profiles.values.keyed { $0.profileEntry?.value?["name"]?.asText ?? "" }
        #expect(Set(content.keys) == ["Lea", "Mini"])
        for (name, lists) in expected {
            #expect(Set(content[name]?.keys.map { $0 } ?? []) == Set(lists.keys))
            for (list, entries) in lists { #expect(content[name]?[list] == entries, Comment(rawValue: "\(name) \(list)")) }
        }
    }

    @Test func aCollectionComesBackWithItsShows() async throws {
        defer { cleanUp() }
        try await connectBoth()
        let id = try #require(phone.session.collections.create(name: "Urlaub")).id
        for name in ["a", "b"] { phone.session.collections.toggle(SavedTitle(item: series(name)), in: id) }
        for device in [phone, tablet] { await device.sync() }

        phone.session.collections.delete(id)
        await phone.sync()
        #expect(cloud.text?.contains("ard:b") == true)
        #expect(await !phone.repository.hasNewChanges())
        tablet.session.collections.rename(id, to: "Ferien")
        for device in [tablet, phone, tablet] { await device.sync() }

        for device in [phone, tablet] {
            #expect(device.session.collections.collections.map(\.name) == ["Ferien"])
            #expect(device.session.collections.collections.first?.shows.map(\.id) == ["ard:b", "ard:a"])
        }
        tablet.session.collections.delete(id)
        for device in [tablet, phone] { await device.sync() }
        #expect(phone.session.collections.collections.isEmpty)
    }

    /// The check for new episodes waits for the network while the sync changes the same list.
    @Test func aSeriesThatArrivesIsNotLostToTheCheck() async throws {
        defer { cleanUp() }
        try await connectBoth()
        phone.session.following.follow(series("a"))
        for device in [phone, tablet] { await device.sync() }
        var checked = tablet.session.following.series[0]
        checked.knownIds = ["known"]
        phone.session.following.follow(series("b"))
        for device in [phone, tablet] { await device.sync() }

        tablet.session.following.save(checked)

        #expect(tablet.session.following.series.map(\.id) == ["ard:b", "ard:a"])
        #expect(await !tablet.repository.hasNewChanges())
    }
}

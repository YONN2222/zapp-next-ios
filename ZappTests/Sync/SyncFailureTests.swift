import Foundation
import Testing
@testable import Zapp

/// What happens when the server, the file or the clock do not play along.
@MainActor
struct SyncFailureTests {
    private let cloud: FakeCloud
    private let phone: TestDevice
    private let tablet: TestDevice

    init() {
        cloud = FakeCloud()
        phone = TestDevice(cloud)
        tablet = TestDevice(cloud)
    }

    private func cleanUp() {
        phone.cleanUp()
        tablet.cleanUp()
    }

    @Test func afterEveryFailureItWaitsLonger() async throws {
        defer { cleanUp() }
        try await phone.connect()
        cloud.nextStatuses = Array(repeating: 503, count: 20)
        let start = Date()

        var triedAfter: [Int] = []
        for minute in stride(from: 0, through: 300, by: 5) {
            phone.now = start + Double(minute * 60)
            let count = cloud.requests.count
            await phone.syncByItself()
            if cloud.requests.count > count { triedAfter.append(minute) }
        }
        #expect(triedAfter == [0, 15, 45, 105, 225])

        // The user never waits, and afterwards everything is as before
        cloud.nextStatuses = []
        #expect(await phone.sync() == nil)
        let count = cloud.requests.count
        await phone.syncByItself()
        #expect(cloud.requests.count == count + 1)
        // Neither does a new version of the app
        cloud.nextStatuses = [503]
        await phone.sync()
        phone.restart(appVersion: "2")
        await phone.syncByItself()
        #expect(phone.state.problem == nil)
    }

    @Test func threeRefusedSignInsStopItUntilTheUserActs() async throws {
        defer { cleanUp() }
        try await phone.connect()
        cloud.nextStatuses = Array(repeating: 401, count: 4)

        for day in 0..<5 {
            phone.now = Date() + Double(day) * 25 * 3600
            await phone.syncByItself()
        }
        #expect(phone.state.problem == .signIn)
        #expect(cloud.requests.count == 3)

        #expect(await phone.sync() == .signIn)
        #expect(await phone.sync() == nil)
    }

    @Test func aFullCloudDoesNotKeepTheChangesOfOthersAway() async throws {
        defer { cleanUp() }
        try await phone.connect()
        try await tablet.connect()
        await phone.toggle("a")
        for device in [phone, tablet] { await device.sync() }
        await phone.toggle("c")
        await phone.sync()
        await tablet.toggle("b")
        cloud.nextStatuses = [nil, 507]

        #expect(await tablet.sync() == .full)

        // "c" is there, and the own change still has to be sent
        #expect(Set(tablet.savedIds) == ["ard:a", "ard:b", "ard:c"])
        #expect(await tablet.repository.hasNewChanges())
        for device in [tablet, phone] { await device.sync() }
        #expect(phone.savedIds == tablet.savedIds)
        #expect(await !tablet.repository.hasNewChanges())
    }

    @Test func aFileThatIsAlmostTooLargeIsNamedUntilItIsSmaller() async throws {
        defer { cleanUp() }
        try await phone.connect()
        await phone.toggle("a")
        await phone.sync()
        let small = try #require(cloud.text)
        let notes = String(repeating: "x", count: SyncClient.almostTooManyBytes)
        cloud.replace(#""version":1"#, with: #""version":1,"notes":"\#(notes)""#)

        // The second time the server says that nothing has changed
        for _ in 0..<2 { #expect(await phone.sync() == .almostTooLarge) }
        cloud.put(small)
        #expect(await phone.sync() == nil)
    }

    @Test func aNewerAppReadsWhatTheOldOneDidNotUnderstand() async throws {
        defer { cleanUp() }
        try await phone.connect()
        await phone.toggle("a")
        await phone.sync()
        // As if the old app had only understood a part of the title
        let known = phone.session.savedItems.changes.all
        phone.session.savedItems.bring([SavedTitle(content: .item(series("a")), savedAt: Date(timeIntervalSince1970: 5))], removing: [])
        phone.session.savedItems.changes.bring(known)
        await phone.sync()
        #expect(phone.session.savedItems.titles[0].savedAt.timeIntervalSince1970 == 5)

        phone.restart(appVersion: "2")
        await phone.sync()

        #expect(phone.session.savedItems.titles[0].savedAt.timeIntervalSince1970 > 5)
        #expect(!phone.state.isUpdated)
    }

    /// The clock of the phone was a year ahead.
    @Test func aChangeAlwaysWinsAgainstWhatTheDeviceHadBefore() async throws {
        defer { cleanUp() }
        try await phone.connect()
        try await tablet.connect()
        phone.session.savedItems.changes.bring(["ard:a": EntryChange(changedAt: (Date() + 365 * 24 * 3600).syncTime)])
        await phone.toggle("a")
        for device in [phone, tablet] { await device.sync() }

        await tablet.toggle("a")
        for device in [tablet, phone] { await device.sync() }

        #expect(phone.savedIds.isEmpty)
    }

    @Test func damageOfTheServerIsNamedAndNothingIsLost() async throws {
        defer { cleanUp() }
        try await phone.connect()
        await phone.toggle("a")
        cloud.hasFolder = true

        for (status, problem) in [(423, SyncProblem.busy), (507, .full), (503, .server)] {
            cloud.nextStatuses = [nil, status]
            #expect(await phone.sync() == problem)
        }
        #expect(await phone.sync() == nil)
        #expect(phone.savedIds == ["ard:a"])
    }

    @Test func impossibleTimesAreLimited() async throws {
        defer { cleanUp() }
        try await phone.connect()
        await phone.toggle("a")
        await phone.sync()
        let times = ["1969-01-01T00:00:00Z", "1970-01-01T00:00:00Z", "9999-01-01T00:00:00Z", "gestern", ""]
        let entries = times.enumerated().map { index, time in
            let item = #"{"id":"\#(index)","source":"ard","kind":"series","title":"x"}"#
            return #""ard:\#(index)":{"changedAt":7,"changedBy":"x","value":{"item":\#(item),"savedAt":"\#(time)"}}"#
        }
        cloud.replace(#""saved":{"#, with: #""saved":{\#(entries.joined(separator: ",")),"#)

        #expect(await phone.sync() == nil)

        #expect(phone.savedIds == ["ard:2", "ard:a", "ard:1", "ard:0"])
        #expect(phone.session.savedItems.titles.map(\.savedAt.timeIntervalSince1970).max() == 4_102_444_800)
        #expect(cloud.text?.contains("gestern") == true && cloud.text?.contains("9999-01-01") == true)
    }

    @Test func onlyTheKeychainKnowsThePassword() async throws {
        defer { cleanUp() }
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let password = SecretStorage.inMemory()
        let state = SyncState(storage: defaults, appVersion: "1")
        let repository = SyncRepository(profiles: phone.profiles, state: state, client: FakeServer.client, password: password)
        try await repository.connect(cloud.account, onlyHere: [])

        #expect(password.load() == Data("app-password".utf8))
        let stored = String(decoding: try #require(defaults.data(forKey: "sync")), as: UTF8.self)
        #expect(stored.contains("remote.php"))
        #expect(!stored.contains("app-password"))
        let backup = String(decoding: try phone.profiles.makeBackup().data(), as: UTF8.self)
        #expect(!backup.contains(state.deviceId) && !backup.contains("remote.php"))

        // A password that is gone does not stop anybody from disconnecting
        password.delete()
        await repository.sync(isAskedByUser: true)
        #expect(state.problem == .keyStore)
        try await repository.disconnect(deletesFile: false)
        #expect(state.account == nil)
    }

    @Test func theStartOnlyAsksAfterFifteenMinutes() {
        let now = Date()
        #expect(SyncStarter.isOld(nil, now: now))
        #expect(!SyncStarter.isOld(now - 14 * 60, now: now))
        #expect(SyncStarter.isOld(now - 16 * 60, now: now))
        #expect(SyncStarter.isOld(now + 60, now: now))
    }
}

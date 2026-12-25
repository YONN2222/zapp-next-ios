import Foundation
import Testing
@testable import Zapp

/// Profiles that appear, change and disappear on the devices of a user.
@MainActor
struct SyncedProfilesTests {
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

    private func syncBoth() async {
        for device in [phone, tablet] { await device.sync() }
    }

    private func cleanUp() {
        phone.cleanUp()
        tablet.cleanUp()
    }

    /// Both have something of their own and the profile "Lea".
    private func shareLea() async throws -> Profile {
        try await connectBoth()
        for device in [phone, tablet] { await device.toggle("own") }
        let lea = await phone.createProfile("Lea", picture: "king", saved: "x")
        await syncBoth()
        #expect(tablet.last.name == "Lea")
        return lea
    }

    @Test func newProfilesAppearAndTheUnusedOneMakesRoom() async throws {
        defer { cleanUp() }
        try await connectBoth()
        let lea = await phone.createProfile("Lea", picture: "king", saved: "a")
        #expect(phone.profiles.activate(lea.id))
        await syncBoth()
        #expect(tablet.last.picture == "king")
        // The open one stays until somebody opens another
        #expect(tablet.names.count == 2)
        #expect(tablet.profiles.activate(tablet.last.id))
        #expect(tablet.savedIds == ["ard:a"])

        tablet.profiles.update(tablet.last.id, name: "Lena", picture: "elf")
        #expect(await tablet.repository.hasNewChanges())
        for device in [tablet, phone] { await device.sync() }

        for device in [phone, tablet] {
            #expect(device.names == ["Lena"])
            #expect(device.first.picture == "elf")
        }
    }

    @Test func aNewDeviceDoesNotBringItsEmptyProfileAlong() async throws {
        defer { cleanUp() }
        phone.profiles.update(phone.first.id, name: "Lea", picture: "king")
        await phone.toggle("a")
        _ = await phone.createProfile("Mini", picture: "elf", saved: "b")
        try await phone.connect()
        await phone.sync()
        tablet.session.settings.showsHero = false

        let firstTime = try await tablet.repository.findProfiles(cloud.account)
        #expect(firstTime.localProfiles.isEmpty)
        #expect(firstTime.choices.count == 2)
        let leaId = try #require(firstTime.choices.first { firstTime.file.profiles[$0]?.profileEntry?.value?["name"] == .text("Lea") })
        try await tablet.repository.connect(cloud.account, onlyHere: [], chosenId: leaId, in: firstTime.file)
        await tablet.sync()
        await phone.sync()

        for device in [phone, tablet] {
            #expect(device.names == ["Lea", "Mini"])
            #expect(device.savedIds == ["ard:a"])
        }
        #expect(tablet.profiles.session.profileId == tablet.first.id)
        #expect(!tablet.session.settings.showsHero)
    }

    @Test func twoEmptyDevicesWriteNothingAndTheFirstEntryIsShared() async throws {
        defer { cleanUp() }
        try await connectBoth()
        phone.profiles.create(name: "Gast", picture: "red")
        await syncBoth()
        #expect(cloud.text == nil)
        #expect(await !phone.repository.hasNewChanges())

        await phone.toggle("a")
        #expect(await phone.repository.hasNewChanges())
        await syncBoth()

        #expect(tablet.savedIds == ["ard:a"])
        #expect(tablet.names.count == 1)
    }

    /// For example with a download, a reminder or a changed setting.
    @Test func aFirstProfileThatWasUsedNeverDisappears() async throws {
        defer { cleanUp() }
        _ = await phone.createProfile("Lea", picture: "king", saved: "a")
        try await phone.connect()
        await phone.sync()
        try await tablet.connect()
        await tablet.sync()
        tablet.session.reminders.toggle(ProgramReminder(channelId: "arte", channelName: "ARTE", title: "x", start: .distantFuture))

        #expect(tablet.profiles.activate(tablet.last.id))
        await tablet.sync()
        #expect(tablet.names.count == 2)

        tablet.profiles.session(of: tablet.first).reminders
            .toggle(ProgramReminder(channelId: "arte", channelName: "ARTE", title: "x", start: .distantFuture))
        await tablet.sync()
        #expect(tablet.names == ["Lea"])
    }

    @Test func aDeletedProfileDisappearsEverywhereAlsoWithANewFile() async throws {
        defer { cleanUp() }
        let lea = try await shareLea()

        phone.profiles.delete(lea.id)
        #expect(await phone.repository.hasNewChanges())
        await phone.sync()
        // A change that is not in the file yet does not bring it back
        tablet.profiles.update(tablet.last.id, name: "Lena", picture: "elf")
        await syncBoth()

        for device in [phone, tablet] {
            #expect(device.names.count == 1)
            #expect(await !device.repository.hasNewChanges())
        }
        #expect(cloud.text?.contains("Lena") == false)
        cloud.delete()
        for device in [phone, tablet, phone] { await device.sync() }
        for device in [phone, tablet] { #expect(device.names.count == 1) }
    }

    @Test func aNewProfileWithTheNameOfADeletedOneStays() async throws {
        defer { cleanUp() }
        let lea = try await shareLea()
        phone.profiles.delete(lea.id)
        let new = await phone.createProfile("Lea", picture: "elf", saved: "y")
        // Also with one that is still empty
        #expect(phone.profiles.create(name: "Lea ", picture: "red") != nil)
        // Signing in again changes nothing about it
        let firstTime = try await phone.repository.findProfiles(cloud.account)
        #expect(firstTime.links[new.id] == nil && firstTime.file.profiles.count == 1)

        await syncBoth()

        #expect(phone.names.count == 3)
        #expect(phone.profiles.profiles[1].id == new.id)
        let arrived = try #require(tablet.profiles.profiles.first { $0.name == "Lea" })
        #expect(tablet.names.count == 2)
        #expect(tablet.profiles.session(of: arrived).savedItems.titles.map(\.id) == ["ard:y"])
    }

    @Test func signingInWithAnotherSpellingKeepsWhatIsNotSentYet() async throws {
        defer { cleanUp() }
        let lea = try await shareLea()
        await phone.toggle("own")
        phone.profiles.delete(lea.id)
        let address = cloud.account.folderUrl.absoluteString + "/"
        let other = SyncAccount(folderUrl: try #require(URL(string: address)), name: "lea", password: "app-password")
        try await phone.repository.connect(other, onlyHere: [])
        await syncBoth()

        for device in [phone, tablet] {
            #expect(device.names.count == 1)
            #expect(device.savedIds.isEmpty)
        }
        // Somebody else with the same address is another account
        let stranger = SyncAccount(folderUrl: cloud.account.folderUrl, name: "tom", password: "app-password")
        try await phone.repository.connect(stranger, onlyHere: [])
        #expect(phone.state.links.isEmpty && phone.state.deletedProfiles.isEmpty)
    }

    /// The user goes on using the app while the file is prepared. The long history gives the test enough time for it.
    @Test(arguments: [0, 20, 60, 150])
    func aProfileDeletedWhileItIsPreparedStaysDeleted(delay: Int) async throws {
        defer { cleanUp() }
        try await connectBoth()
        await phone.toggle("own")
        phone.session.history.add((0..<1000).map { HistoryEntry(show: TestShow.make(id: "ard:\($0)"), start: .now) })
        let lea = await phone.createProfile("Lea", picture: "king", saved: "x")
        let sync = Task { [phone] in await phone.sync() }
        try await Task.sleep(for: .milliseconds(delay))
        phone.profiles.delete(lea.id)
        _ = await sync.value

        await syncBoth()

        for device in [phone, tablet] { #expect(device.names.count == 1) }
        #expect(cloud.text?.contains("Lea") == false)
    }

    @Test func anEmptyProfileThatComesBackIsNothingNew() async throws {
        defer { cleanUp() }
        try await connectBoth()
        await phone.toggle("own")
        let guest = try #require(phone.profiles.create(name: "Gast", picture: "red"))
        phone.state.setSynced(guest.id, false)
        phone.state.setSynced(guest.id, true)
        await phone.sync()

        #expect(await !phone.repository.hasNewChanges())
    }

    @Test func theOpenProfileIsNeverTakenAway() async throws {
        defer { cleanUp() }
        let lea = try await shareLea()
        let copy = tablet.last
        #expect(tablet.profiles.activate(copy.id))
        await tablet.toggle("a")

        phone.profiles.delete(lea.id)
        for device in [phone, tablet, tablet] { await device.sync() }

        #expect(tablet.savedIds == ["ard:a", "ard:x"])
        #expect(tablet.state.onlyHere == [copy.id])
        #expect(cloud.text?.contains("ard:a") == false)
        // The user wants it back everywhere
        tablet.state.setSynced(copy.id, true)
        for device in [tablet, phone] { await device.sync() }
        #expect(phone.last.name == "Lea")
    }

    @Test func switchingAProfileOnAgainNeverDeletesIt() async throws {
        defer { cleanUp() }
        let lea = try await shareLea()
        let copy = tablet.last
        tablet.state.setSynced(copy.id, false)
        phone.profiles.delete(lea.id)
        await syncBoth()

        tablet.state.setSynced(copy.id, true)
        #expect(await tablet.repository.hasNewChanges())
        for device in [tablet, phone] { await device.sync() }

        #expect(phone.last.name == "Lea")
        #expect(tablet.last.id == copy.id)
        #expect(await !tablet.repository.hasNewChanges())
        // The old one stays deleted next to the new one
        let isDeleted = try SyncFile(data: Data((cloud.text ?? "").utf8)).profiles.values.map(\.isDeleted)
        #expect(isDeleted.filter { $0 }.count == 1 && isDeleted.count == 3)
    }

    @Test func aPrivateProfileStaysPrivateAlsoAfterSigningInAgain() async throws {
        defer { cleanUp() }
        await phone.toggle("own")
        let secret = await phone.createProfile("Geheim", picture: "black", saved: "x")
        try await phone.connect(onlyHere: [secret.id])
        await phone.sync()
        #expect(cloud.text?.contains("Geheim") == false)
        #expect(try await phone.repository.findProfiles(cloud.account).onlyHere == [secret.id])
        try await phone.repository.disconnect(deletesFile: false)
        #expect(phone.state.onlyHere == [secret.id])
        try await phone.connect(onlyHere: phone.state.onlyHere)

        // The same name comes from another device, but it is neither joined nor added
        _ = await tablet.createProfile("Geheim", picture: "red", saved: "y")
        try await tablet.connect()
        for device in [tablet, phone] { await device.sync() }
        #expect(phone.profiles.profiles.filter { $0.name == "Geheim" }.map(\.picture) == ["black"])
        #expect(await !phone.repository.hasNewChanges())
    }

    @Test func aKidsProfileArrivesLockedAndWithoutTheClassicSearch() async throws {
        defer { cleanUp() }
        try await connectBoth()
        #expect(phone.profiles.kidsPin.set("4711"))
        _ = await phone.createProfile("Mini", picture: "elf", saved: "kika", isKids: true)
        await phone.sync()
        let show = #"{"id":"x1","topic":"","title":"x","channel":"NDR","url_video":"https://example.org/a.mp4","timestamp":0,"size":0,"filmlisteTimestamp":0}"#
        let value = #"{"show":\#(show),"savedAt":"2026-12-24T20:00:00Z"}"#
        cloud.replace(#""saved":{"#, with: #""saved":{"x1":{"changedAt":5,"changedBy":"x","value":\#(value)},"#)

        await tablet.sync()

        let mini = tablet.last
        #expect(mini.isKids)
        #expect(tablet.profiles.needsNewPin(toOpen: mini.id))
        #expect(!tablet.profiles.activate(mini.id))
        #expect(tablet.profiles.session(of: mini).savedItems.titles.map(\.id) == ["ard:kika"])
        #expect(cloud.text?.contains(#""x1""#) == true)
        #expect(cloud.text?.contains("4711") == false)
    }

    @Test func aProfileThatDoesNotSayForWhomItIsStaysOut() async throws {
        defer { cleanUp() }
        _ = await phone.createProfile("Mini", picture: "elf", saved: "x")
        try await phone.connect()
        await phone.sync()
        cloud.replace(#""isKids":false"#, with: #""isKids":"true""#)

        try await tablet.connect()
        #expect(await tablet.sync() == nil)

        #expect(tablet.names.count == 1)
        #expect(cloud.text?.contains("Mini") == true)
    }

    @Test func withoutRoomTheOthersAreStillSynced() async throws {
        defer { cleanUp() }
        try await connectBoth()
        _ = await phone.createProfile("Lea", picture: "king", saved: "x")
        await phone.toggle("a")
        for number in 2...ProfileStore.maximumCount { tablet.profiles.create(name: "Gast \(number)", picture: "red") }
        await phone.sync()

        #expect(await tablet.sync() == .tooManyProfiles)
        #expect(tablet.savedIds == ["ard:a"])
        #expect(cloud.text?.contains("Lea") == true)
        // The message stays without loading the file again, and with room the profile arrives
        #expect(await tablet.sync() == .tooManyProfiles)
        #expect(cloud.requests.last?.value(forHTTPHeaderField: "If-None-Match") != nil)
        tablet.profiles.delete(tablet.last.id)
        #expect(await tablet.sync() == nil)
        #expect(tablet.last.name == "Lea")
    }

    @Test func aProfileDeletedDuringItsFirstSyncStaysDeleted() async throws {
        defer { cleanUp() }
        try await connectBoth()
        await phone.toggle("own")
        let lea = await phone.createProfile("Lea", picture: "king", saved: "x")
        cloud.beforeWrite = { [cloud, phone] in
            cloud.beforeWrite = {}
            phone.profiles.delete(lea.id)
        }

        for device in [phone, phone, tablet] { await device.sync() }

        for device in [phone, tablet] { #expect(device.names.count == 1) }
        #expect(cloud.text?.contains("Lea") == false)
    }

    @Test func aNewProfileKeepsItsIdEvenIfNoAnswerArrives() async throws {
        defer { cleanUp() }
        try await phone.connect()
        await phone.toggle("a")
        cloud.hasFolder = true
        cloud.nextStatuses = [nil, 500]
        #expect(await phone.sync() == .server)
        let id = try #require(phone.state.links[phone.first.id])
        phone.profiles.update(phone.first.id, name: "Lea", picture: "king")

        #expect(await phone.sync() == nil)

        #expect(try Array(SyncFile(data: Data((cloud.text ?? "").utf8)).profiles.keys) == [id])
    }
}

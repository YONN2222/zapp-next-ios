import Foundation
import Testing
@testable import Zapp

extension KidsPin {
    /// The keychain is shared by all tests and refuses apps without a signature.
    static func inMemory(defaults: UserDefaults = UserDefaults(suiteName: UUID().uuidString)!) -> KidsPin {
        KidsPin(storage: .inMemory(), defaults: defaults)
    }
}

extension SecretStorage {
    static func inMemory() -> SecretStorage {
        var stored: Data?
        return SecretStorage(
            load: { stored },
            save: { data in
                stored = data
                return true
            },
            delete: { stored = nil }
        )
    }
}

@MainActor
struct KidsPinTests {
    private let defaults = UserDefaults(suiteName: UUID().uuidString)!
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func onlyTheRightPinIsAcceptedAndItIsNotReadable() throws {
        let storage = SecretStorage.inMemory()
        let pin = KidsPin(storage: storage, defaults: defaults)
        #expect(!pin.isSet)
        #expect(!pin.check("1234"))
        #expect(!pin.set("123"))
        #expect(pin.set("1234"))

        #expect(pin.check("1234"))
        #expect(!pin.check("1235"))
        let first = try #require(storage.load())
        #expect(!String(decoding: first, as: UTF8.self).contains("1234"))
        // Another salt, so the same PIN never looks the same
        #expect(pin.set("1234"))
        #expect(storage.load() != first)
    }

    @Test func afterFiveWrongTriesItIsBlockedAlsoAfterARestart() {
        let storage = SecretStorage.inMemory()
        let pin = KidsPin(storage: storage, defaults: defaults)
        #expect(pin.set("1234"))
        for _ in 0..<4 { #expect(!pin.check("0000", now: start)) }
        #expect(pin.secondsBlocked(now: start) == nil)
        #expect(!pin.check("0000", now: start))
        #expect(pin.secondsBlocked(now: start) == 30)

        let restarted = KidsPin(storage: storage, defaults: defaults)
        #expect(!restarted.check("1234", now: start + 29))
        #expect(!restarted.check("0000", now: start + 31))
        #expect(restarted.secondsBlocked(now: start + 31) == 60)
        #expect(restarted.check("1234", now: start + 92))

        // From the beginning again
        #expect(!restarted.check("0000", now: start + 93))
        #expect(restarted.secondsBlocked(now: start + 93) == nil)
    }
}

extension KidsPinTests {
    @Test func aWrongClockDoesNotBlockForLongerThanAnHour() {
        let pin = KidsPin(storage: .inMemory(), defaults: defaults)
        #expect(pin.set("1234"))
        for _ in 0..<5 { #expect(!pin.check("0000", now: start + 365 * 86_400)) }

        #expect(pin.secondsBlocked(now: start) == 3600)
        #expect(pin.secondsBlocked(now: start + 1800) == 1800)
        #expect(pin.check("1234", now: start + 3601))
    }
}

@MainActor
struct KidsProfileTests {
    private let device = UserDefaults(suiteName: UUID().uuidString)!
    private let pin = KidsPin.inMemory()

    private func makeStore(firstId: String = UUID().uuidString) -> ProfileStore {
        ProfileStore(
            device: device, downloads: DownloadStore(defaults: device), firstId: firstId,
            oldFolder: URL.temporaryDirectory.appending(path: UUID().uuidString), kidsPin: pin
        )
    }

    @Test func aKidsProfileIsOnlyLeftWithThePin() throws {
        let store = makeStore()
        defer { store.profiles.forEach { ProfileStorage(profileId: $0.id).delete() } }
        let adult = store.active
        #expect(pin.set("1234"))
        let kid = try #require(store.create(name: "Mini", picture: "elf", isKids: true))
        // Into it without a PIN
        #expect(store.activate(kid.id))
        #expect(store.session.isKids)

        #expect(!store.activate(adult.id))
        #expect(!store.activate(adult.id, pin: "4321"))
        store.delete(kid.id)
        #expect(store.active == kid)

        // What a link or a notification does
        store.request(adult.id)
        #expect(store.active == kid)
        #expect(store.requested == adult)

        #expect(store.activate(adult.id, pin: "1234"))
        #expect(store.active == adult)
        #expect(store.requested == nil)

        store.delete(kid.id)
        #expect(store.profiles == [adult])
        #expect(!pin.isSet)
    }

    @Test func theLinkOfAWidgetWaitsForTheChosenProfile() throws {
        let firstId = UUID().uuidString
        let store = makeStore(firstId: firstId)
        defer { store.profiles.forEach { ProfileStorage(profileId: $0.id).delete() } }
        #expect(pin.set("1234"))
        let kid = try #require(store.create(name: "Mini", picture: "elf", isKids: true))
        #expect(store.activate(kid.id))

        let restarted = makeStore(firstId: firstId)
        #expect(restarted.isChoosing)
        restarted.open(.channel("arte"))
        #expect(restarted.session.navigator.target == nil)
        // Somebody closes the panel of the PIN and tries again
        restarted.request(firstId)
        restarted.cancelRequest()
        restarted.request(firstId)
        #expect(restarted.activate(firstId, pin: "1234"))
        restarted.openRequestedTarget()
        #expect(restarted.session.navigator.target == .channel("arte"))

        restarted.open(.channel("zdf"))
        #expect(restarted.session.navigator.target == .channel("zdf"))
    }

    @Test func aLostPinLeadsNowhereAndANewOneIsNeededBefore() throws {
        let store = makeStore()
        defer { store.profiles.forEach { ProfileStorage(profileId: $0.id).delete() } }
        let adult = store.active
        #expect(store.create(name: "Mini", picture: "elf", isKids: true) == nil)
        #expect(pin.set("1234"))
        let kid = try #require(store.create(name: "Mini", picture: "elf", isKids: true))

        pin.remove()
        #expect(!store.activate(kid.id))
        store.request(kid.id)
        #expect(store.requested == kid)
        #expect(pin.set("5678"))
        #expect(store.activate(kid.id))

        pin.remove()
        #expect(!store.activate(adult.id))
        #expect(!store.activate(adult.id, pin: "5678"))
        #expect(!store.canDelete(kid.id))
        store.delete(kid.id)
        #expect(store.active == kid)
    }

    @Test func theLastAdultProfileCanNotBeDeleted() throws {
        let store = makeStore()
        defer { store.profiles.forEach { ProfileStorage(profileId: $0.id).delete() } }
        let adult = store.active
        #expect(pin.set("1234"))
        let kid = try #require(store.create(name: "Mini", picture: "elf", isKids: true))

        #expect(!store.canDelete(adult.id))
        store.delete(adult.id)
        #expect(store.profiles == [adult, kid])
        #expect(store.active == adult)

        // With a second one the next profile is never the kids profile
        let other = try #require(store.create(name: "Zwei", picture: "red"))
        store.delete(adult.id)
        #expect(store.profiles == [kid, other])
        #expect(store.active == other)
    }

    /// The tap on a notification of a grown-up while a child is watching.
    @Test func theTargetOfANotificationWaitsForThePin() throws {
        let store = makeStore()
        defer { store.profiles.forEach { ProfileStorage(profileId: $0.id).delete() } }
        let adult = store.active
        #expect(pin.set("1234"))
        let kid = try #require(store.create(name: "Mini", picture: "elf", isKids: true))
        store.activate(kid.id)

        store.request(adult.id, target: .myList)
        store.cancelRequest()
        store.openRequestedTarget()
        #expect(store.session.navigator.target == nil)

        store.request(adult.id, target: .myList)
        #expect(store.active == kid)
        #expect(store.session.navigator.target == nil)
        #expect(store.activate(adult.id, pin: "1234"))
        store.openRequestedTarget()
        #expect(store.session.navigator.target == .myList)
    }

    @Test func theChoiceAtTheStartDoesNotLeadAroundThePin() throws {
        let store = makeStore()
        #expect(!store.isChoosing)
        let adult = store.active
        #expect(pin.set("1234"))
        let kid = try #require(store.create(name: "Mini", picture: "elf", isKids: true))
        store.activate(kid.id)

        let restarted = makeStore()
        defer { restarted.profiles.forEach { ProfileStorage(profileId: $0.id).delete() } }
        #expect(restarted.isChoosing == restarted.session.settings.asksForProfile)
        restarted.request(adult.id)
        #expect(restarted.active == kid)
        restarted.request(kid.id)
        #expect(!restarted.isChoosing)
    }
}

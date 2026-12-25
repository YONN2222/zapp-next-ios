import Foundation
import Testing
@testable import Zapp

struct ArrangementTests {
    /// The search tab of the system is always at the end, whatever the user has chosen.
    @Test func searchKeepsThePlaceTheUserGaveIt() {
        #expect(MainDestination.search.role(in: [.home, .live, .search, .myList]) == nil)
        #expect(MainDestination.search.role(in: [.home, .search]) == .search)
        #expect(MainDestination.home.role(in: [.search, .home]) == nil)
    }

    private let keys = ["a", "b", "c", "d"]

    @Test func startsInTheDefaultOrder() {
        #expect(Arrangement().visible(keys) == keys)
    }

    @Test func movesAndHidesAndSurvivesStorage() {
        var arrangement = Arrangement()
        arrangement.move(keys, from: [0], to: 3)
        arrangement.setHidden(true, "c", of: keys)
        let restored = Arrangement(rawValue: arrangement.rawValue)

        #expect(restored.ordered(keys) == ["b", "c", "a", "d"])
        #expect(restored.visible(keys) == ["b", "a", "d"])
        #expect(restored == arrangement)
    }

    @Test func movesUp() {
        var arrangement = Arrangement()
        arrangement.move(keys, from: [3], to: 1)
        #expect(arrangement.ordered(keys) == ["a", "d", "b", "c"])
    }

    @Test func newKeyComesAfterItsDefaultNeighbourAndUnknownOnesAreIgnored() {
        var arrangement = Arrangement()
        arrangement.move(["a", "b", "old", "d"], from: [3], to: 0)

        #expect(arrangement.ordered(["new", "a", "b", "c", "d"]) == ["new", "d", "a", "b", "c"])
    }
}

@MainActor
struct AppSettingsTests {
    private let device = UserDefaults(suiteName: UUID().uuidString)!
    private let profile = UserDefaults(suiteName: UUID().uuidString)!

    @Test func valuesSurviveARestart() {
        let settings = AppSettings(device: device, profile: profile)
        settings.cardSize = .large
        settings.homeRows.setHidden(true, "crime", of: ["comedy", "crime"])

        #expect(AppSettings(device: device, profile: profile).cardSize == .large)
        #expect(AppSettings(device: device, profile: profile).homeRows.visible(["comedy", "crime"]) == ["comedy"])
    }

    @Test func unknownValueGivesTheDefault() {
        device.set("huge", forKey: "appearance_cardSize")
        #expect(AppSettings(device: device, profile: profile).cardSize == .normal)
    }

    @Test func resetOnlyChangesItsPage() {
        let settings = AppSettings(device: device, profile: profile)
        settings.cardSize = .large
        settings.showsHero = false

        settings.reset(.appearance)

        #expect(AppSettings(device: device, profile: profile).cardSize == .normal)
        #expect(settings.cardSize == .normal)
        #expect(!AppSettings(device: device, profile: profile).showsHero)
    }
}

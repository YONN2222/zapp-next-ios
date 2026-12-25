import Foundation
import Testing
@testable import Zapp

@MainActor
struct KidsRuleTests {
    private let kidsFilter = ChannelFilter(isForKids: true)

    private func item(_ id: String, channel: String? = "ZDF", isForKids: Bool? = nil, minimumAge: Int? = nil) -> CatalogItem {
        CatalogItem(id: id, source: .zdf, kind: .video, title: id, channel: channel, isForKids: isForKids, minimumAge: minimumAge)
    }

    @Test func onlyWhatIsSurelyForChildrenStays() {
        #expect(kidsFilter.shows(item("kika", channel: "KiKA")))
        #expect(kidsFilter.shows(item("marked", isForKids: true, minimumAge: 6)))
        #expect(!kidsFilter.shows(item("unclear")))
        #expect(!kidsFilter.shows(item("no", isForKids: false)))
        #expect(!kidsFilter.shows(item("too old", isForKids: true, minimumAge: 12)))
        #expect(!kidsFilter.shows(item("too old", channel: "KiKA", minimumAge: 16)))
        #expect(kidsFilter.shows(liveId: "kika"))
        #expect(!kidsFilter.shows(liveId: "zdf"))
    }

    @Test func everythingInARowForChildrenCountsAsBeingForThem() {
        let rows = [
            CatalogRow(id: "1", title: "Zauberhafte Märchen", items: [item("tale"), item("scary", minimumAge: 12)]),
            CatalogRow(id: "2", title: "Krimis", items: [item("crime")])
        ]
        #expect(kidsFilter.visible(rows).map { $0.items.map(\.id) } == [["tale"], []])
        #expect(ChannelFilter().visible(rows) == rows)
    }

    @Test(arguments: [("FSK12", 12), ("FSK 6", 6), ("FSK0", 0), ("none", nil), ("NONE", nil)] as [(String, Int?)])
    func ratingsOfTheBroadcastersAreUnderstood(rating: String, age: Int?) {
        #expect(CatalogItem.minimumAge(from: rating) == age)
    }

    @Test func everyPageIsTheOneForChildrenAndSearchFindsOnlyTheirs() async throws {
        let items = ["a", "b", "c"].map { item($0, isForKids: true) } + [item("crime")]
        let source = FakeCatalogSource(.zdf, rows: [CatalogRow(id: "1", title: "Serien", items: items)])
        source.results = items
        var filter = kidsFilter
        let store = HomeRowsStore(directory: .temporaryDirectory.appending(path: UUID().uuidString))
        let catalog = CatalogRepository(sources: [source], homeRowsStore: store, channelFilter: { filter })

        #expect(try await catalog.loadPage(.home).flatMap(\.items).map(\.id) == ["a", "b", "c"])
        #expect(try await catalog.search("a").map(\.id) == ["a", "b", "c"])
        #expect(source.pages == [.kids])
        await #expect(throws: CatalogError.noSourceAvailable) { try await catalog.loadVideo(item("d", minimumAge: 16)) }
        #expect(source.videoRequests == 0)

        // The list did not name the age
        source.videoAge = 16
        await #expect(throws: CatalogError.noSourceAvailable) { try await catalog.loadVideo(item("d")) }

        // Another profile gets the normal page, not the one for children
        filter = ChannelFilter()
        _ = try await catalog.loadPage(.home)
        #expect(source.pages == [.kids, .home])
        // Stored with the rating, so a kids profile refuses it later too
        let show = try await catalog.loadVideoAhead(item("d"))
        #expect(show.catalogItem?.minimumAge == 16)
        let stored = try JSONDecoder().decode(MediathekShow.self, from: JSONEncoder().encode(show))
        #expect(stored.minimumAge == 16)
        filter = kidsFilter
        await #expect(throws: CatalogError.noSourceAvailable) { try await catalog.loadVideo(item("d")) }
    }
}

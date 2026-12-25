import Foundation
import Testing
@testable import Zapp

@MainActor
struct CollectionTests {
    private let defaults = UserDefaults(suiteName: UUID().uuidString)!
    private let ownRows: OwnRowStore
    private let store: CollectionStore

    init() {
        ownRows = OwnRowStore(defaults: defaults)
        store = CollectionStore(storage: defaults, ownRows: ownRows)
    }

    private func title(_ name: String, day: Double) -> SavedTitle {
        let item = CatalogItem(id: name, source: .ard, kind: .series, title: name)
        return SavedTitle(content: .item(item), savedAt: Date(timeIntervalSince1970: day * 86_400))
    }

    private func names(_ id: ShowCollection.ID) -> [String] {
        store.collection(id)?.sortedShows.map(\.name) ?? []
    }

    @Test func showsAreSortedByDateTitleOrHand() throws {
        let id = try #require(store.create(name: "Urlaub")).id
        for (name, day) in [("b", 3), ("Ä", 1), ("c", 2)] { store.toggle(title(name, day: Double(day)), in: id) }

        #expect(names(id) == ["b", "c", "Ä"])
        store.sort(id, by: .title)
        #expect(names(id) == ["Ä", "b", "c"])
        store.sort(id, by: .manual)
        #expect(names(id) == ["c", "Ä", "b"])
        store.move("ard:b", to: 0, in: id)
        store.move("ard:c", to: 7, in: id)
        #expect(names(id) == ["b", "c", "Ä"])

        let restarted = CollectionStore(storage: defaults, ownRows: ownRows)
        #expect(restarted.collections == store.collections)
    }

    @Test func showCanBeInSeveralCollectionsAndDeletingOneKeepsTheOthers() throws {
        let holiday = try #require(store.create(name: "Urlaub"))
        let kids = try #require(store.create(name: "Kinder"))
        let show = title("a", day: 1)
        store.toggle(show, in: holiday.id)
        store.toggle(show, in: kids.id)
        ownRows.toggle(holiday)
        store.rename(holiday.id, to: " Ferien ")
        #expect(ownRows.rows.map(\.name) == ["Ferien"])

        store.delete(holiday.id)

        #expect(store.collections.map(\.name) == ["Kinder"])
        #expect(names(kids.id) == ["a"])
        #expect(ownRows.rows.isEmpty)
        store.toggle(show, in: kids.id)
        #expect(names(kids.id).isEmpty)
    }

    @Test func emptyNamesAndTooManyAreRefused() {
        #expect(store.create(name: "  ") == nil)
        for number in 1...CollectionStore.maximumCount { store.create(name: "\(number)") }
        #expect(store.create(name: "51") == nil)
        store.add([ShowCollection(name: "from a backup")])
        #expect(store.collections.count == CollectionStore.maximumCount)
    }

    @Test func rowsOfCollectionsCountToTheOwnRows() throws {
        for number in 1...OwnRowStore.maximumCount { ownRows.toggle(try #require(store.create(name: "\(number)"))) }
        ownRows.toggle(try #require(store.create(name: "11")))
        #expect(ownRows.rows.count == OwnRowStore.maximumCount)
    }

    @Test func homeShowsCollectionsWithShowsAsOwnRows() throws {
        let collection = try #require(store.create(name: "Urlaub"))
        ownRows.toggle(collection)
        func ids() -> [String] {
            HomeLayout.sections(
                rows: [], arrangement: Arrangement(), ownRows: ownRows.rows, ownItems: [:], collections: store.collections
            ).map(\.id)
        }
        let key = "collection-" + collection.id.uuidString

        #expect(!ids().contains(key))
        store.toggle(title("a", day: 1), in: collection.id)
        #expect(ids().contains(key))
    }
}

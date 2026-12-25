import Foundation
import Testing
@testable import Zapp

@MainActor
struct SavedItemStoreTests {
    private let defaults = UserDefaults(suiteName: UUID().uuidString)!
    private let series = CatalogItem(id: "1", source: .ard, kind: .series, title: "Serie")
    private let film = CatalogItem(id: "1", source: .zdf, kind: .video, title: "Film")

    @Test func listSurvivesARestartWithTheLastTitleFirst() {
        let store = SavedItemStore(storage: defaults)
        store.toggle(series)
        store.toggle(TestShow.make(id: "classic"))
        store.toggle(film)

        let restarted = SavedItemStore(storage: defaults)
        #expect(restarted.titles == store.titles)
        #expect(restarted.titles.map(\.id) == ["zdf:1", "classic", "ard:1"])
        #expect(restarted.items == [film, series])
    }

    @Test func secondToggleRemovesOnlyTheItemOfThatSource() {
        let store = SavedItemStore(storage: defaults)
        store.toggle(series)
        store.toggle(film)
        store.toggle(series)

        #expect(store.items == [film])
        #expect(!SavedItemStore(storage: defaults).contains(series))
    }

    @Test func videoSavedInTheClassicSearchAndTheCatalogIsOneTitle() {
        let store = SavedItemStore(storage: defaults)
        store.toggle(film)
        #expect(store.contains("zdf:1"))
        store.toggle(TestShow.make(id: "zdf:1"))
        #expect(store.titles.isEmpty)
    }
}

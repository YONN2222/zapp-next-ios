import Foundation
import Testing
@testable import Zapp

@MainActor
struct PersonalRowsTests {
    private let settings: AppSettings
    private let history: HistoryStore
    private let savedItems: SavedItemStore
    private let library: MediathekRepository
    private let personal: PersonalRows
    private let arte = FakeCatalogSource(.arte)
    private let catalog: CatalogRepository
    private let now = Date()

    init() throws {
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        settings = AppSettings(profile: defaults)
        history = HistoryStore(settings: settings, storage: defaults, folder: folder)
        savedItems = SavedItemStore(storage: defaults)
        library = MediathekRepository(profileId: "test", storage: defaults, downloadStore: DownloadStore(defaults: defaults))
        let collections = CollectionStore(storage: defaults, ownRows: OwnRowStore(defaults: defaults))
        personal = PersonalRows(
            settings: settings, history: history, savedItems: savedItems, library: library, collections: collections
        )
        catalog = CatalogRepository(sources: [arte], homeRowsStore: HomeRowsStore(directory: folder))
    }

    private func series(_ name: String) -> CatalogItem {
        CatalogItem(id: name, source: .arte, kind: .series, title: name)
    }

    private var rows: [CatalogRow] {
        [
            CatalogRow(id: "crime", title: "", items: (1...8).map { series("Krimi \($0)") }),
            CatalogRow(id: "comedy", title: "", items: (1...8).map { series("Comedy \($0)") })
        ]
    }

    private func finished(_ name: String, daysAgo: Double) -> HistoryEntry {
        let end = now.addingTimeInterval(-daysAgo * 86_400)
        return HistoryEntry(
            id: UUID(), showId: "arte:\(name) Folge 1", title: "Folge 1", channel: "ARTE", seriesId: "arte:" + name, seriesTitle: name,
            genre: "crime", start: end.addingTimeInterval(-3000), end: end, playedSeconds: 3000, length: 3000, share: 1
        )
    }

    private func watchFiveSeries() {
        history.add((1...5).map { finished("Krimi \($0)", daysAgo: Double($0)) })
    }

    private func row(_ id: String) -> [String]? {
        personal.rows.first { $0.id == id }?.items.map(\.title)
    }

    @Test func rowsComeFromTheHistoryWithoutShowingAnythingTwice() async throws {
        watchFiveSeries()
        arte.recommendations = (1...6).map { series("Tipp \($0)") }

        await personal.update(from: rows, catalog: catalog, now: now)

        let forYou = try #require(row("for_you"))
        #expect(forYou.first == "Krimi 6")
        #expect(!forYou.contains("Krimi 1"))
        let because = try #require(personal.rows.first { $0.id == "because_watched" })
        #expect(because.title.contains("Krimi 1"))
        #expect(because.items.first?.title == "Tipp 1")
        #expect(Set(because.items.map(\.title)).isDisjoint(with: forYou))
    }

    @Test func choiceStaysUntilAnotherShowIsFinished() async {
        watchFiveSeries()
        await personal.update(from: rows, catalog: catalog, now: now)
        let first = row("for_you")

        savedItems.toggle(series("Krimi 6"))
        await personal.update(from: rows, catalog: catalog, now: now)
        #expect(row("for_you") == first)

        history.add([finished("Krimi 7", daysAgo: 0)])
        await personal.update(from: rows, catalog: catalog, now: now)
        #expect(row("for_you")?.contains("Krimi 6") == false)
        #expect(row("for_you")?.contains("Krimi 7") == false)
    }

    @Test func withoutHistoryOnlyTheExpiringVideosAreLeft() async {
        watchFiveSeries()
        settings.remembersHistory = false
        let film = CatalogItem(
            id: "film", source: .arte, kind: .video, title: "Film", availableUntil: now.addingTimeInterval(2 * 86_400)
        )
        savedItems.toggle(film)

        await personal.update(from: rows, catalog: catalog, now: now)

        #expect(personal.rows.map(\.id) == ["expiring"])
        // One is enough for this row, and it does not take the film away from the others
        let home = RowJoiner(groups: .shared).withoutRepetitions(personal.rows + [CatalogRow(id: "drama", title: "", items: [film, series("A"), series("B")])])
        #expect(home.map(\.items.count) == [1, 3])
    }

    @Test func anOlderUpdateDoesNotBringBackWhatWasSwitchedOff() async throws {
        watchFiveSeries()
        arte.recommendations = (1...6).map { series("Tipp \($0)") }
        arte.delay = .milliseconds(300)
        let older = Task { await personal.update(from: rows, catalog: catalog, now: now) }
        try await wait { arte.recommendationRequests == 1 }

        settings.remembersHistory = false
        await personal.update(from: rows, catalog: catalog, now: now)
        await older.value

        #expect(personal.rows.isEmpty)
    }

    @Test func aStartedShowThatTheHistoryDoesNotKnowIsNotOffered() async {
        watchFiveSeries()
        var episode = TestShow.make(id: "arte:x")
        episode.seriesId = "arte:Krimi 6"
        library.savePlaybackPosition(show: episode, position: 100, duration: 1000)

        await personal.update(from: rows, catalog: catalog, now: now)

        #expect(row("for_you")?.first == "Krimi 7")
    }
}

import Foundation
import Testing
@testable import Zapp

@MainActor
struct CatalogRepositoryTests {
    let store = HomeRowsStore(directory: .temporaryDirectory.appending(path: UUID().uuidString))
    let failure = URLError(.badServerResponse)

    func item(_ id: String, _ source: Broadcaster, kind: CatalogItemKind = .video) -> CatalogItem {
        CatalogItem(id: id, source: source, kind: kind, title: id)
    }

    func row(_ id: String, _ source: Broadcaster, items: [String] = ["1", "2", "3"]) -> CatalogRow {
        CatalogRow(id: id, title: "\(source.rawValue) \(id)", items: items.map { item($0, source) })
    }

    func repository(_ sources: [FakeCatalogSource], clock: Clock = Clock(), timeout: Duration = .seconds(10)) -> CatalogRepository {
        CatalogRepository(sources: sources, homeRowsStore: store, timeout: timeout, now: { clock.date })
    }

    final class Clock {
        var date = Date(timeIntervalSince1970: 0)
    }

    // MARK: Switched off channels

    @Test func aMediathekThatIsOffIsNotAskedAndItsShowsAreGone() async throws {
        let ard = FakeCatalogSource(.ard, rows: [CatalogRow(id: "k", title: "Krimis", items: ["1", "2", "3"].map { item($0, .ard) } + [
            CatalogItem(id: "copy", source: .ard, kind: .video, title: "Kopie", channel: "ZDFneo"),
            CatalogItem(id: "wdr", source: .ard, kind: .video, title: "Aus Köln", channel: "WDR")
        ])])
        ard.results = ard.rows[0].items
        let zdf = FakeCatalogSource(.zdf, rows: [row("a", .zdf)])
        var filter = ChannelFilter(mediathekenOff: ["zdf"], channelsOff: ["wdr"])
        let catalog = CatalogRepository(sources: [ard, zdf], homeRowsStore: store, channelFilter: { filter })

        #expect(try await catalog.loadPage(.films).flatMap(\.items).map(\.id) == ["1", "2", "3"])
        #expect(try await catalog.search("a").map(\.id) == ["1", "2", "3"])
        #expect(zdf.pageRequests == 0)
        #expect(zdf.queries.isEmpty)
        // Saved shows of it still play
        #expect(try await catalog.loadVideo(item("1", .zdf)).id == "zdf:1")

        // Switched on again, what is already loaded comes back without another request
        filter = ChannelFilter()
        #expect(try await catalog.loadPage(.films).contains { $0.items.contains { $0.id == "wdr" } })
        #expect(ard.pageRequests == 1)
    }

    // MARK: Similar shows

    @Test func similarShowsAreThoseOfTheSourceAndThenOfTheSameGenre() async throws {
        let arte = FakeCatalogSource(.arte, rows: [CatalogRow(id: "k", title: "Krimis", items: ["1", "2", "3"].map { item($0, .arte) })])
        arte.recommendations = [item("9", .arte), item("1", .arte)]
        let catalog = repository([arte])
        _ = try await catalog.loadPage(.films)

        #expect(await catalog.similarShows(to: item("1", .arte)).map(\.id) == ["9", "2", "3"])

        arte.error = failure
        // Asked once a day, also after a restart. A failed request is not remembered.
        #expect(await catalog.similarShows(to: item("1", .arte)).map(\.id) == ["9", "2", "3"])
        #expect(await repository([arte]).similarShows(to: item("1", .arte), minimum: 1).map(\.id) == ["9"])
        #expect(await catalog.similarShows(to: item("2", .arte)).isEmpty)
    }

    @Test func aBroadcasterThatIsOffIsNotAskedForSimilarShows() async throws {
        let arte = FakeCatalogSource(.arte), ard = FakeCatalogSource(.ard)
        arte.recommendations = [item("9", .arte)]
        ard.rows = [CatalogRow(id: "k", title: "Krimis", items: ["1", "2", "3"].map { item($0, .ard) })]
        var filter = ChannelFilter(mediathekenOff: ["arte"])
        let catalog = CatalogRepository(sources: [arte, ard], homeRowsStore: store, channelFilter: { filter })
        let rows = try await catalog.loadPage(.films)

        #expect(await catalog.similarShows(to: item("1", .arte), genre: "crime", rows: rows, minimum: 1).map(\.source).contains(.arte) == false)
        #expect(arte.recommendationRequests == 0)

        filter = ChannelFilter()
        #expect(await catalog.similarShows(to: item("1", .arte), minimum: 1).map(\.id) == ["9"])
        #expect(arte.recommendationRequests == 1)
    }

    // MARK: Merging

    @Test func rowsAreInterleavedInSourceOrder() async throws {
        let ard = FakeCatalogSource(.ard, rows: [row("a", .ard), row("b", .ard), row("c", .ard)])
        ard.delay = .milliseconds(50)
        let zdf = FakeCatalogSource(.zdf, rows: [row("a", .zdf)])
        let arte = FakeCatalogSource(.arte, rows: [row("a", .arte), row("b", .arte)])

        let rows = try await repository([ard, zdf, arte]).loadPage(.home)

        #expect(rows.map(\.id) == ["current_topics:ard a", "current_topics:zdf a", "current_topics:arte a", "current_topics:ard b", "current_topics:arte b", "current_topics:ard c"])
    }

    @Test func moreItemsComeFromEverySourceAndAFailedOneCanBeRepeated() async throws {
        let ard = FakeCatalogSource(.ard)
        let zdf = FakeCatalogSource(.zdf)
        ard.rowPages = ["2": CatalogItemPage(items: [item("3", .ard), item("4", .ard)], nextPage: "3")]
        let row = CatalogRow(
            id: "crime", title: "", items: ["1", "2", "3"].map { item($0, .ard) },
            nextPages: [CatalogRowPage(source: .ard, address: "2"), CatalogRowPage(source: .zdf, address: "2")]
        )

        let more = try await repository([ard, zdf]).loadMore(of: row)

        #expect(more.items.map(\.id) == ["1", "2", "3", "4"])
        #expect(more.nextPages == [CatalogRowPage(source: .ard, address: "3"), CatalogRowPage(source: .zdf, address: "2")])
    }

    @Test func emptyRowsAndRepeatedItemsAreDropped() async throws {
        let ard = FakeCatalogSource(.ard, rows: [row("empty", .ard, items: []), row("full", .ard, items: ["1", "2", "3", "1"])])

        let rows = try await repository([ard]).loadPage(.home)

        #expect(rows.map(\.id) == ["current_topics:ard full"])
        #expect(rows.first?.items.map(\.id) == ["1", "2", "3"])
    }

    // MARK: Errors

    @Test func failingSourceIsLeftOut() async throws {
        let ard = FakeCatalogSource(.ard, error: failure)
        let zdf = FakeCatalogSource(.zdf, rows: [row("a", .zdf)])

        let rows = try await repository([ard, zdf]).loadPage(.series)

        #expect(rows.map(\.id) == ["current_topics:zdf a"])
    }

    @Test func slowSourceIsLeftOut() async throws {
        let ard = FakeCatalogSource(.ard, rows: [row("a", .ard)])
        ard.delay = .seconds(30)
        let zdf = FakeCatalogSource(.zdf, rows: [row("a", .zdf)])

        let rows = try await repository([ard, zdf], timeout: .milliseconds(200)).loadPage(.series)

        #expect(rows.map(\.id) == ["current_topics:zdf a"])
    }

    @Test func pageFailsWhenNoSourceDelivers() async {
        let sources = [FakeCatalogSource(.ard, error: failure), FakeCatalogSource(.zdf, error: failure)]

        await #expect(throws: CatalogError.noSourceAvailable) {
            try await repository(sources).loadPage(.home)
        }
    }

    @Test func pageFailsWhenAllAnswersAreEmpty() async {
        let ard = FakeCatalogSource(.ard, rows: [row("a", .ard, items: [])])

        await #expect(throws: CatalogError.noSourceAvailable) {
            try await repository([ard]).loadPage(.home)
        }
    }

    // MARK: Pages

    @Test func aPageThatIsOnItsWayIsNotAskedForAgain() async throws {
        let ard = FakeCatalogSource(.ard)
        ard.delay = .milliseconds(50)
        ard.rowPages = ["2": CatalogItemPage(items: [item("4", .ard)])]
        ard.seasons = [Season(title: "Staffel 1", page: EpisodePage(episodes: [Episode(item: item("1", .ard))], nextPage: "e2"))]
        ard.episodePages = ["e2": EpisodePage(episodes: [Episode(item: item("2", .ard))])]
        let repository = repository([ard])
        var firstRow = row("a", .ard)
        firstRow.nextPages = [CatalogRowPage(source: .ard, address: "2")]
        let grid = AllItemsModel(row: firstRow, catalog: repository)
        let details = DetailsModel(item: item("serie", .ard, kind: .series), catalog: repository)
        await details.load(startedShows: [], choice: SourceChoice())

        async let nearTheEnd: Void = grid.loadMore()
        async let atTheEnd: Void = grid.loadMore()
        async let episodesNearTheEnd: Void = details.loadMoreEpisodes()
        async let episodesAtTheEnd: Void = details.loadMoreEpisodes()
        _ = await (nearTheEnd, atTheEnd, episodesNearTheEnd, episodesAtTheEnd)

        #expect(ard.requestedPages.sorted() == ["2", "e2"])
        #expect(grid.row.items.map(\.id) == ["1", "2", "3", "4"])
        #expect(details.season?.episodes.map(\.shown.item.id) == ["1", "2"])
    }

    @Test func aPageThatNamesItselfAsTheNextOneIsTheLast() async throws {
        let ard = FakeCatalogSource(.ard)
        ard.rowPages = ["2": CatalogItemPage(items: [item("4", .ard)], nextPage: "2")]
        ard.seasons = [Season(title: "Staffel 1", firstPage: "e1")]
        ard.episodePages = ["e1": EpisodePage(episodes: [Episode(item: item("1", .ard))], nextPage: "e1")]
        let repository = repository([ard])
        var firstRow = row("a", .ard)
        firstRow.nextPages = [CatalogRowPage(source: .ard, address: "2")]

        #expect(try await repository.loadMore(of: firstRow).nextPages.isEmpty)
        let series = try await repository.loadMoreEpisodes(of: item("serie", .ard, kind: .series), seasonIndex: 0)
        #expect(series.seasons.first?.episodes.count == 1)
        #expect(series.seasons.first?.nextPage == nil)
    }

    // MARK: Search

    @Test func searchInterleavesResultsAndTrimsTheQuery() async throws {
        let ard = FakeCatalogSource(.ard)
        ard.results = [item("1", .ard), item("2", .ard)]
        let zdf = FakeCatalogSource(.zdf)
        zdf.results = [item("1", .zdf)]

        let results = try await repository([ard, zdf]).search("  tatort ")

        #expect(results.map(\.libraryId) == ["ard:1", "zdf:1", "ard:2"])
        #expect(ard.queries == ["tatort"])
    }

    @Test func searchShowsASeriesWithTwoIdsOnce() async throws {
        let zdf = FakeCatalogSource(.zdf)
        zdf.results = ["1", "2"].map { CatalogItem(id: $0, source: .zdf, kind: .series, title: "Tatort Syrien") }

        #expect(try await repository([zdf]).search("tatort").map(\.id) == ["1"])
    }

    @Test func searchLeavesOutFailingSources() async throws {
        let ard = FakeCatalogSource(.ard, error: failure)
        let zdf = FakeCatalogSource(.zdf)
        zdf.results = [item("1", .zdf)]

        #expect(try await repository([ard, zdf]).search("tatort").map(\.libraryId) == ["zdf:1"])
    }

    @Test func searchFailsOnlyWhenEverySourceFails() async throws {
        let failing = FakeCatalogSource(.ard, error: failure)
        await #expect(throws: CatalogError.noSourceAvailable) {
            try await repository([failing]).search("tatort")
        }

        #expect(try await repository([failing, FakeCatalogSource(.zdf)]).search("tatort").isEmpty)
    }

    @Test func emptyQueryAsksNobody() async throws {
        let ard = FakeCatalogSource(.ard, error: failure)

        #expect(try await repository([ard]).search("  ").isEmpty)
        #expect(ard.queries.isEmpty)
    }
}

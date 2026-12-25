import Foundation
import Testing
@testable import Zapp

/// What is asked for again, and when.
extension CatalogRepositoryTests {
    @Test func rowsThatAreOffAreNotLoadedUntilSomebodyWantsThem() async throws {
        let source = FakeCatalogSource(.ard, rows: [CatalogRow(id: "a", title: "A", items: (1...5).map {
            CatalogItem(id: "\($0)", source: .ard, kind: .series, title: "\($0)")
        })])
        let store = HomeRowsStore(directory: .temporaryDirectory.appending(path: UUID().uuidString))
        var groups: Set<String> = ["new"]
        func open() async throws {
            _ = try await CatalogRepository(sources: [source], homeRowsStore: store, homeGroups: { groups }).loadPage(.home)
        }

        try await open()
        try await open()
        #expect(source.homeGroups == [["new"]])
        // One row more has to be asked for, one less does not
        groups = ["new", "crime"]
        try await open()
        groups = ["crime"]
        try await open()
        #expect(source.homeGroups == [["new"], ["new", "crime"]])
    }

    @Test func emptyAnswerDoesNotReplaceGoodRows() async throws {
        let clock = Clock()
        let ard = FakeCatalogSource(.ard, rows: [row("a", .ard)])
        let repository = repository([ard], clock: clock)
        _ = try await repository.loadPage(.home)

        clock.date += 60 * 60
        ard.rows = []

        #expect(try await repository.loadPage(.home).map(\.id) == ["current_topics:ard a"])
        #expect(await repository.savedHomeRows().map(\.id) == ["current_topics:ard a"])
    }

    @Test func cancelledLoadKeepsWhatHasArrived() async throws {
        let ard = FakeCatalogSource(.ard, rows: [row("a", .ard)])
        let zdf = FakeCatalogSource(.zdf, rows: [row("a", .zdf)])
        zdf.delay = .seconds(30)
        let repository = repository([ard, zdf], timeout: .seconds(60))

        let load = Task { try await repository.loadPage(.home) }
        while await repository.savedHomeRows().isEmpty {
            try await Task.sleep(for: .milliseconds(10))
        }
        load.cancel()
        await #expect(throws: CancellationError.self) { try await load.value }

        zdf.delay = .zero
        #expect(try await repository.loadPage(.home).map(\.id) == ["current_topics:ard a", "current_topics:zdf a"])
        #expect(ard.pageRequests == 1)
    }

    /// ZDF refuses people who start the app again and again.
    @Test(arguments: [CatalogPage.home, .kids])
    func aStartWithinHalfAnHourAsksNobody(page: CatalogPage) async throws {
        let clock = Clock()
        let ard = FakeCatalogSource(.ard, rows: [row("a", .ard)])
        _ = try await repository([ard], clock: clock).loadPage(page)

        clock.date += 29 * 60
        let restarted = repository([ard], clock: clock)
        #expect(try await restarted.loadPage(page).map(\.id) == ["current_topics:ard a"])
        #expect(ard.pageRequests == 1)
        _ = try await restarted.loadPage(page, isForced: true)
        #expect(ard.pageRequests == 2)

        clock.date += 31 * 60
        _ = try await repository([ard], clock: clock).loadPage(page)
        #expect(ard.pageRequests == 3)
        // The clock was set back
        clock.date -= 60 * 60
        _ = try await repository([ard], clock: clock).loadPage(page)
        #expect(ard.pageRequests == 4)
    }

    @Test func newRowsWaitWhileSomebodyIsFurtherDown() async throws {
        let ard = FakeCatalogSource(.ard, rows: [row("a", .ard)])
        let model = CatalogPageModel(page: .home, catalog: repository([ard]))
        await model.load()
        model.isScrolled = true
        ard.rows = [row("b", .ard)]

        await model.load(isForced: true, waits: true)
        #expect(model.rows.map(\.id) == ["current_topics:ard a"])
        model.isScrolled = false
        #expect(model.rows.map(\.id) == ["current_topics:ard b"])
    }

    @Test func pageIsLoadedAgainAfterHalfAnHour() async throws {
        let clock = Clock()
        let ard = FakeCatalogSource(.ard, rows: [row("a", .ard)])
        let repository = repository([ard], clock: clock)

        _ = try await repository.loadPage(.films)
        clock.date += 29 * 60
        _ = try await repository.loadPage(.films)
        #expect(ard.pageRequests == 1)

        clock.date += 60
        _ = try await repository.loadPage(.films)
        #expect(ard.pageRequests == 2)
    }

    @Test func outdatedRowsAreUsedWhenLoadingFails() async throws {
        let clock = Clock()
        let ard = FakeCatalogSource(.ard, rows: [row("a", .ard)])
        let repository = repository([ard], clock: clock)
        _ = try await repository.loadPage(.films)

        clock.date += 60 * 60
        ard.error = failure

        #expect(try await repository.loadPage(.films).map(\.id) == ["current_topics:ard a"])
    }

    @Test func failedSourceIsAskedAgainWhileOthersComeFromTheCache() async throws {
        let ard = FakeCatalogSource(.ard, error: failure)
        let zdf = FakeCatalogSource(.zdf, rows: [row("a", .zdf)])
        let repository = repository([ard, zdf])
        _ = try await repository.loadPage(.home)

        ard.error = nil
        ard.rows = [row("a", .ard)]

        #expect(try await repository.loadPage(.home).map(\.id) == ["current_topics:ard a", "current_topics:zdf a"])
        #expect(zdf.pageRequests == 1)
    }

    @Test func homeRowsSurviveARestart() async throws {
        let ard = FakeCatalogSource(.ard, rows: [row("a", .ard)])
        _ = try await repository([ard]).loadPage(.home)

        let restarted = repository([FakeCatalogSource(.ard, error: failure)])

        #expect(await restarted.savedHomeRows().map(\.id) == ["current_topics:ard a"])
        #expect(try await restarted.loadPage(.home).map(\.id) == ["current_topics:ard a"])
    }

    @Test func otherPagesAreNotSavedAsHome() async throws {
        let ard = FakeCatalogSource(.ard, rows: [row("a", .ard)])
        let repository = repository([ard])

        _ = try await repository.loadPage(.series)

        #expect(await repository.savedHomeRows().isEmpty)
    }

    @Test func unreadableHomeFileIsIgnored() async throws {
        try FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
        try Data("broken".utf8).write(to: store.fileURL(.home, .ard))

        #expect(await repository([FakeCatalogSource(.ard)]).savedHomeRows().isEmpty)
    }

    @Test func seriesIsAskedOnceFromItsOwnSource() async throws {
        let ard = FakeCatalogSource(.ard)
        let zdf = FakeCatalogSource(.zdf)
        let repository = repository([ard, zdf])
        let series = item("1", .zdf, kind: .series)

        _ = try await repository.loadSeries(series)
        _ = try await repository.loadSeries(series)

        #expect(zdf.seriesRequests == 1)
        #expect(ard.seriesRequests == 0)
    }

    @Test func seriesIsLoadedAgainAfterFifteenMinutes() async throws {
        let clock = Clock()
        let ard = FakeCatalogSource(.ard)
        let repository = repository([ard], clock: clock)
        let series = item("1", .ard, kind: .series)

        _ = try await repository.loadSeries(series)
        clock.date += 15 * 60
        _ = try await repository.loadSeries(series)

        #expect(ard.seriesRequests == 2)
    }

    @Test func episodesKnowTheirSeriesAlsoOnLaterPages() async throws {
        let arte = FakeCatalogSource(.arte)
        var own = item("2", .arte)
        own.subtitle = "Eigener Titel"
        arte.seasons = [Season(title: "Staffel 1", page: EpisodePage(episodes: [Episode(item: item("1", .arte))], nextPage: "2"))]
        arte.episodePages = ["2": EpisodePage(episodes: [Episode(item: own), Episode(item: item("3", .arte))])]
        let repository = repository([arte])
        let series = CatalogItem(id: "RC-1", source: .arte, kind: .series, title: "The Paradise")

        _ = try await repository.loadSeries(series)
        let episodes = try await repository.loadMoreEpisodes(of: series, seasonIndex: 0).seasons.first?.episodes ?? []

        #expect(episodes.map(\.item.subtitle) == ["The Paradise", "Eigener Titel", "The Paradise"])
        #expect(episodes.allSatisfy { $0.item.seriesId == "arte:RC-1" })
    }

    @Test func seasonsAreAscending() async throws {
        let arte = FakeCatalogSource(.arte)
        let titles = ["Staffel 10", "Specials", "Staffel 2"]
        arte.seasons = titles.map { Season(title: $0, firstPage: $0) }

        let details = try await repository([arte]).loadSeries(item("1", .arte, kind: .series))

        #expect(details.seasons.map(\.title) == ["Staffel 2", "Staffel 10", "Specials"])
    }

    @Test func videoGetsTheLibraryIdAndTheImageOfItsItem() async throws {
        let image = URL(string: "https://example.org/image.jpg")!
        let film = CatalogItem(id: "1", source: .ard, kind: .video, title: "Film", landscapeImageUrl: image)

        let show = try await repository([FakeCatalogSource(.ard)]).loadVideo(film)

        #expect(show.id == "ard:1")
        #expect(show.imageUrl == image.absoluteString)
    }

    @Test func episodeHasTheGenreOfItsSeries() async throws {
        let ard = FakeCatalogSource(.ard, rows: [CatalogRow(id: "row", title: "Krimis", items: ["s", "s2", "s3"].map { item($0, .ard, kind: .series) })])
        let repository = repository([ard])
        _ = try await repository.loadPage(.series)
        var episode = item("e", .ard)
        #expect(try await repository.loadVideo(episode).genre == nil)

        episode.seriesId = "ard:s"
        #expect(try await repository.loadVideo(episode).genre == "crime")
    }

    @Test func addressLoadedAheadIsUsedOnceAndNotForLong() async throws {
        let clock = Clock()
        let ard = FakeCatalogSource(.ard)
        let repository = repository([ard], clock: clock)
        let film = item("1", .ard)

        _ = try await repository.loadVideoAhead(film)
        clock.date += 4 * 60
        #expect(try await repository.loadVideo(film).id == "ard:1")
        #expect(ard.videoRequests == 1)

        // It may have been the address that did not work
        _ = try await repository.loadVideo(film)
        #expect(ard.videoRequests == 2)

        _ = try await repository.loadVideoAhead(film)
        clock.date += 4 * 60
        // Coming back to the page does not make the address younger
        _ = try await repository.loadVideoAhead(film)
        clock.date += 60
        _ = try await repository.loadVideo(film)
        #expect(ard.videoRequests == 4)
    }
}

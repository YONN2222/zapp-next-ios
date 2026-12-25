import Foundation
import Testing
@testable import Zapp

@MainActor
struct SeriesStartTests {
    private let item = CatalogItem(id: "serie", source: .ard, kind: .series, title: "Serie")
    private let source = FakeCatalogSource(.ard)

    private func episode(_ id: String, _ number: Int? = nil) -> Episode {
        Episode(item: CatalogItem(id: id, source: .ard, kind: .video, title: id), number: number)
    }

    private func started(_ id: String, season: String, position: TimeInterval, playedAt: TimeInterval = 1) -> PersistedMediathekShow {
        var show = TestShow.make(id: "ard:\(id)")
        show.seriesId = item.libraryId
        show.seasonTitle = season
        var persisted = PersistedMediathekShow(id: 1, apiId: show.id, show: show, createdAt: .now, updatedAt: .now)
        persisted.playbackPosition = position
        persisted.videoDuration = 100
        persisted.lastPlayedBackAt = Date(timeIntervalSince1970: playedAt)
        return persisted
    }

    private func start(_ shows: PersistedMediathekShow...) async throws -> SeriesStart {
        source.seasons = [
            Season(title: "Staffel 2", firstPage: "2"),
            Season(title: "Staffel 1", page: EpisodePage(episodes: [episode("1a", 1), episode("1b", 2)]))
        ]
        source.episodePages = ["2": EpisodePage(episodes: [episode("2a", 1), episode("2b", 2)])]
        return try await CatalogRepository(sources: [source]).loadStart(of: item, startedShows: shows)
    }

    @Test func newViewersStartWithTheFirstEpisodeAndNothingElseIsLoaded() async throws {
        let start = try await start()

        #expect(start.nextEpisode?.item.id == "1a")
        #expect(start.seasonIndex == 0)
        #expect(source.requestedPages.isEmpty)
    }

    @Test func blockedEpisodesAreSkipped() async throws {
        var blocked = episode("a", 1)
        blocked.isBlocked = true
        // The other sources only name the country
        var abroad = episode("b", 2)
        abroad.item.countryLimit = CountryLimit(allowed: ["CH"])
        source.seasons = [Season(title: "Staffel 1", page: EpisodePage(episodes: [blocked, episode("x", 2), abroad, episode("d", 4)]))]
        func next(_ shows: [PersistedMediathekShow] = [], country: String? = "DE") async throws -> String? {
            try await CatalogRepository(sources: [source], country: { country }).loadStart(of: item, startedShows: shows).nextEpisode?.item.id
        }
        let watched = started("x", season: "Staffel 1", position: 96)

        #expect(try await next() == "x")
        #expect(try await next([watched]) == "d")
        #expect(try await next([watched], country: "CH") == "b")

        let series = UnitedSeries(offers: [try await CatalogRepository(sources: [source], country: { "DE" }).loadSeries(item)])
        #expect(series.seasons[0].episodes.map(\.isBlocked) == [true, false, true, false])
        #expect(series.nextEpisode(startedShows: [watched]) == .episode(season: 0, episode: 3))

        // Then the page of the series says it
        source.seasons = [Season(title: "Staffel 1", page: EpisodePage(episodes: [blocked]))]
        #expect(try await next() == "a")
    }

    @Test func unfinishedEpisodeIsContinuedInItsSeason() async throws {
        let start = try await start(
            started("1a", season: "Staffel 1", position: 99),
            started("2b", season: "Staffel 2", position: 30, playedAt: 2)
        )

        #expect(start.nextEpisode?.item.id == "2b")
        #expect(start.seasonIndex == 1)
    }

    @Test func finishedEpisodeLeadsToTheNextOneAcrossSeasons() async throws {
        #expect(try await start(started("1a", season: "Staffel 1", position: 96)).nextEpisode?.item.id == "1b")
        #expect(try await start(started("1b", season: "Staffel 1", position: 96)).nextEpisode?.item.id == "2a")
        #expect(try await start(started("2b", season: "Staffel 2", position: 96)).nextEpisode?.item.id == "2b")
    }

    @Test func nextEpisodeIsFoundOnLaterPages() async throws {
        source.seasons = [Season(title: "Staffel 1", page: EpisodePage(episodes: [episode("a", 1), episode("b", 2)], nextPage: "2")),
                          Season(title: "Staffel 2", firstPage: "s2")]
        source.episodePages = ["2": EpisodePage(episodes: [episode("c", 3)]), "s2": EpisodePage(episodes: [episode("d", 1)])]
        let repository = CatalogRepository(sources: [source])

        let finished = try await repository.loadStart(of: item, startedShows: [started("b", season: "Staffel 1", position: 96)])
        #expect(finished.nextEpisode?.item.id == "c")
        #expect(finished.seasonIndex == 0)

        let last = try #require(finished.nextEpisode)
        let next = try #require(try await repository.episode(after: last.item))
        #expect(next.item.id == "d")
        #expect(try await repository.episode(after: next.item) == nil)
    }

    /// Before, the page was thrown away and asked for without end.
    @Test(.timeLimit(.minutes(1)))
    func aSecondSeasonWithTheSameTitleGetsItsEpisodes() async throws {
        source.seasons = [Season(title: "Extras", page: EpisodePage(episodes: [episode("a", 1)])), Season(title: "Extras", firstPage: "2")]
        source.episodePages = ["2": EpisodePage(episodes: [episode("b", 1)])]
        let repository = CatalogRepository(sources: [source])
        let first = try await repository.loadSeries(item).seasons[0].episodes[0]

        #expect(try await repository.episode(after: first.item)?.item.id == "b")
        #expect(source.requestedPages == ["2"])
    }

    @Test func nextEpisodeOfARunningShowIsTheNewerOne() async throws {
        source.seasons = [Season(title: "Show", page: EpisodePage(episodes: [episode("new"), episode("old")], nextPage: "2"))]
        let repository = CatalogRepository(sources: [source])
        let episodes = try await repository.loadSeries(item).seasons[0].episodes

        #expect(try await repository.episode(after: episodes[1].item)?.item.id == "new")
        #expect(try await repository.episode(after: episodes[0].item) == nil)
        #expect(source.requestedPages.isEmpty)
    }

    @Test func removedEpisodeIsFollowedByTheNextHigherNumber() async throws {
        source.seasons = [Season(title: "Staffel 1", page: EpisodePage(episodes: [episode("c", 3), episode("e", 5)])),
                          Season(title: "Staffel 2", firstPage: "s2")]
        source.episodePages = ["s2": EpisodePage(episodes: [episode("d", 1)])]
        let repository = CatalogRepository(sources: [source])
        var watched = started("removed", season: "Staffel 1", position: 96)
        func next() async throws -> String? {
            try await repository.loadStart(of: item, startedShows: [watched]).nextEpisode?.item.id
        }

        watched.show.episodeNumber = 4
        #expect(try await next() == "e")
        // Older entries of the library have no number
        watched.show.episodeNumber = nil
        #expect(try await next() == "c")
    }

    @Test func seriesFoundThroughAnEpisodeStillGetsItsTitle() async throws {
        source.seasons = [Season(title: "Staffel 1", page: EpisodePage(episodes: [episode("a", 1), episode("b", 2)]))]
        let repository = CatalogRepository(sources: [source])
        var watched = CatalogItem(id: "a", source: .ard, kind: .video, title: "a")
        watched.seriesId = item.libraryId
        watched.seasonTitle = "Staffel 1"
        _ = try await repository.episode(after: watched)

        #expect(try await repository.loadSeries(item).item.title == "Serie")
    }

    @Test func episodesKnowTheirSeries() async throws {
        let episode = try #require(try await start().nextEpisode?.item)

        #expect(episode.seriesId == "ard:serie")
        #expect(episode.seasonTitle == "Staffel 1")
    }

    @Test func runningShowsStartWithTheNewestEpisodeUnlessOneIsStarted() async throws {
        source.seasons = [Season(title: "2025", firstPage: "2025"), Season(title: "2026", firstPage: "2026")]
        source.episodePages = ["2026": EpisodePage(episodes: [episode("new"), episode("old")], nextPage: "more")]

        let repository = CatalogRepository(sources: [source])

        func next(_ shows: PersistedMediathekShow...) async throws -> String? {
            try await repository.loadStart(of: item, startedShows: shows).nextEpisode?.item.id
        }
        #expect(try await next() == "new")
        #expect(try await next(started("old", season: "2026", position: 96)) == "new")
        #expect(try await next(started("old", season: "2026", position: 30)) == "old")
        // On a page that is not loaded yet
        #expect(try await next(started("older", season: "2026", position: 30)) == "older")
        #expect(source.requestedPages == ["2026"])
    }

    @Test func seasonsWithoutEpisodeNumbersStartWithTheNewestEpisodeOfTheLastOne() async throws {
        source.seasons = [Season(title: "Extras", firstPage: "x"), Season(title: "Staffel 2", firstPage: "2"),
                          Season(title: "Staffel 1", firstPage: "1")]
        source.episodePages = ["1": EpisodePage(episodes: [episode("old")]), "2": EpisodePage(episodes: [episode("new"), episode("older")])]

        let start = try await CatalogRepository(sources: [source]).loadStart(of: item, startedShows: [])

        #expect(start.series.seasons.map(\.title) == ["Staffel 1", "Staffel 2", "Extras"])
        #expect(start.seasonIndex == 1)
        #expect(start.nextEpisode?.item.id == "new")
    }

    @Test func seasonsStayWhenTheFirstPageFails() async throws {
        source.seasons = [Season(title: "Staffel 1", firstPage: "missing"), Season(title: "Staffel 2", firstPage: "2")]

        let start = try await CatalogRepository(sources: [source]).loadStart(of: item, startedShows: [])

        #expect(start.series.seasons.count == 2)
        #expect(start.seasonIndex == 0)
        #expect(start.error is URLError)
    }

    @Test func outdatedCacheKeepsThePagesOnTheScreen() async throws {
        var date = Date(timeIntervalSince1970: 0)
        source.seasons = [Season(title: "Show", page: EpisodePage(episodes: [episode("a")], nextPage: "2"))]
        source.episodePages = ["2": EpisodePage(episodes: [episode("b")], nextPage: "3"), "3": EpisodePage(episodes: [episode("c")])]
        let repository = CatalogRepository(sources: [source], now: { date })

        _ = try await repository.loadMoreEpisodes(of: item, seasonIndex: 0)
        date += 3600
        let season = try await repository.loadMoreEpisodes(of: item, seasonIndex: 0).seasons.first

        #expect(season?.episodes.map(\.item.id) == ["a", "b", "c"])
        #expect(source.seriesRequests == 1)
    }

    @Test func onlyRealSeasonsAreCounted() {
        func count(_ titles: String...) -> Int? {
            SeriesDetails(item: item, seasons: titles.map { Season(title: $0, firstPage: "1") }).seasonCount
        }
        #expect(count("tagesschau") == nil)
        #expect(count("2025", "2026") == nil)
        #expect(count("Staffel 1", "Staffel 2", "Extras") == 2)
    }

    @Test func failedPageKeepsTheLoadedEpisodes() async throws {
        source.seasons = [Season(title: "Show", page: EpisodePage(episodes: [episode("new")], nextPage: "2"))]
        let repository = CatalogRepository(sources: [source])
        _ = try await repository.loadSeries(item)

        await #expect(throws: URLError.self) { try await repository.loadMoreEpisodes(of: item, seasonIndex: 0) }
        #expect(try await repository.loadSeries(item).seasons.first?.episodes.map(\.item.id) == ["new"])

        source.episodePages = ["2": EpisodePage(episodes: [episode("new"), episode("old")])]
        let season = try await repository.loadMoreEpisodes(of: item, seasonIndex: 0).seasons.first
        #expect(season?.episodes.map(\.item.id) == ["new", "old"])
        #expect(season?.nextPage == nil)
    }
}

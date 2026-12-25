import Foundation
import Testing
@testable import Zapp

@MainActor
struct UnitedLoadingTests {
    nonisolated final class Clock: @unchecked Sendable {
        var date = Date(timeIntervalSince1970: 0)
    }

    private let clock = Clock()
    private let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    private let ard = FakeCatalogSource(.ard)
    private let arte = FakeCatalogSource(.arte)

    private func item(_ title: String, _ source: Broadcaster, kind: CatalogItemKind = .series, seconds: Int? = nil) -> CatalogItem {
        CatalogItem(id: title, source: source, kind: kind, title: title, channel: source == .ard ? "ARD" : "ARTE", durationSeconds: seconds)
    }

    private func season(_ source: Broadcaster, _ titles: [String], nextPage: String? = nil) -> Season {
        Season(title: "Staffel 1", page: EpisodePage(episodes: titles.enumerated().map { index, title in
            Episode(item: item(title, source, kind: .video, seconds: 1000 + index * 100), number: index + 1)
        }, nextPage: nextPage))
    }

    private func catalog(filter: ChannelFilter = ChannelFilter()) throws -> CatalogRepository {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let clock = clock
        return CatalogRepository(
            sources: [ard, arte],
            homeRowsStore: HomeRowsStore(directory: folder),
            offerCache: DailyItemCache(file: folder.appending(path: "offers.json"), now: { clock.date }),
            channelFilter: { filter }
        )
    }

    private func fillBoth() {
        ard.seasons = [season(.ard, ["Die Lüge", "Der Nachweis"])]
        arte.seasons = [season(.arte, ["Die Lüge", "Der Nachweis", "Kosher Kroshka"])]
        arte.results = [item("Jossi", .arte), item("Jossi und mehr", .arte)]
    }

    @Test func detailsShowTheEpisodesOfBothAndPlayTheOneThatWorks() async throws {
        fillBoth()
        ard.videoError = VideoBlockedError.region
        let model = DetailsModel(item: item("Jossi", .ard), catalog: try catalog())

        await model.load(startedShows: [], choice: SourceChoice(order: [.ard, .arte]))

        #expect(model.season?.episodes.count == 3)
        #expect(model.offers.map(\.source) == [.ard, .arte])
        #expect(model.channelNames == ["Das Erste", "ARTE"])
        #expect(model.videoError == nil)
        #expect(model.video?.id == "arte:Die Lüge")
    }

    @Test func anEpisodeWatchedAtTheOtherBroadcasterIsContinued() async throws {
        fillBoth()
        let show = TestShow.make(id: "arte:Der Nachweis")
        var watched = PersistedMediathekShow(id: 1, apiId: show.id, show: show, createdAt: Date(), updatedAt: Date())
        watched.playbackPosition = 100
        watched.videoDuration = 1000
        let model = DetailsModel(item: item("Jossi", .ard), catalog: try catalog())

        await model.load(startedShows: [watched], choice: SourceChoice())

        #expect(model.nextEpisode?.number == 2)
        #expect(model.playOffers.map(\.source) == [.ard, .arte])
    }

    @Test func anotherSeriesWithTheSameTitleStaysAway() async throws {
        fillBoth()
        arte.seasons = [season(.arte, ["Etwas", "Ganz", "Anderes"])]
        let model = DetailsModel(item: item("Jossi", .ard), catalog: try catalog())

        await model.load(startedShows: [], choice: SourceChoice())

        #expect(model.offers.map(\.source) == [.ard])
        #expect(model.season?.episodes.count == 2)
    }

    @Test func moreEpisodesOfTheOthersAppearIfOneBroadcasterFails() async throws {
        fillBoth()
        ard.seasons = [season(.ard, ["Die Lüge", "Der Nachweis"], nextPage: "2")]
        arte.seasons = [season(.arte, ["Die Lüge", "Der Nachweis", "Kosher Kroshka"], nextPage: "2")]
        arte.episodePages["2"] = EpisodePage(episodes: [Episode(item: item("Hosen runter", .arte, kind: .video, seconds: 1300), number: 4)])
        let model = DetailsModel(item: item("Jossi", .ard), catalog: try catalog())
        await model.load(startedShows: [], choice: SourceChoice())

        await model.loadMoreEpisodes()

        #expect(model.season?.episodes.compactMap(\.number) == [1, 2, 3, 4])
        #expect(model.episodesFailed)
    }

    @Test func nobodyWaitsForeverForOneOfSeveralBroadcasters() async throws {
        ard.delay = .seconds(30)
        let catalog = CatalogRepository(sources: [ard, arte], homeRowsStore: HomeRowsStore(directory: folder), timeout: .milliseconds(200))

        let shows = try await catalog.loadShows([item("Folge", .ard, kind: .video), item("Folge", .arte, kind: .video)], choice: SourceChoice())

        #expect(shows.map(\.id) == ["arte:Folge"])
    }

    @Test func aBroadcasterThatIsOffIsNotAsked() async throws {
        fillBoth()
        _ = await (try catalog(filter: ChannelFilter(mediathekenOff: ["arte"]))).offers(like: item("Jossi", .ard))
        #expect(arte.queries.isEmpty)
    }

    @Test func eachBroadcasterIsAskedOnceADay() async throws {
        fillBoth()
        #expect(await (try catalog()).offers(like: item("Jossi", .ard)).count == 1)
        // A new repository is the next start of the app
        #expect(await (try catalog()).offers(like: item("Jossi (OV)", .ard)).count == 1)
        #expect(arte.queries.count == 1)

        clock.date.addTimeInterval(24 * 3600 + 1)
        _ = await (try catalog()).offers(like: item("Jossi", .ard))
        #expect(arte.queries.count == 2)
    }

    @Test func aStoredAnswerIsFilteredForEveryProfile() async throws {
        fillBoth()
        // The search results are not marked for children
        #expect(await (try catalog(filter: ChannelFilter(isForKids: true))).offers(like: item("Jossi", .ard)).isEmpty)
        #expect(await (try catalog()).offers(like: item("Jossi", .ard)).count == 1)
        #expect(await (try catalog(filter: ChannelFilter(channelsOff: ["arte"]))).offers(like: item("Jossi", .ard)).isEmpty)
        #expect(arte.queries.count == 1)
    }

    @Test func aFailedSearchIsRepeated() async throws {
        fillBoth()
        arte.error = URLError(.timedOut)
        let catalog = try catalog()
        #expect(await catalog.offers(like: item("Jossi", .ard)).isEmpty)

        arte.error = nil
        #expect(await catalog.offers(like: item("Jossi", .ard)).count == 1)
    }

    @Test func filmsNeedTheSameLength() async throws {
        arte.results = [item("Anna Karenina", .arte, kind: .video, seconds: 7400)]
        let catalog = try catalog()
        #expect(await catalog.offers(like: item("Anna Karenina", .ard, kind: .video, seconds: 7440)).count == 1)
        #expect(await catalog.offers(like: item("Anna Karenina", .ard, kind: .video, seconds: 5400)).isEmpty)
    }
}

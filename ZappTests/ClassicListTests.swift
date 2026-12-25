import Foundation
import Testing
@testable import Zapp

/// The list of MediathekView as a second way to a video. The entries are shortened real ones of 25.12.2026.
@MainActor
struct ClassicListTests {
    /// Remembers what the list was asked for.
    private actor Requests {
        private(set) var all: [MediathekQueryRequest] = []
        func add(_ request: MediathekQueryRequest) { all.append(request) }
    }

    private let requests = Requests()
    private let zdf = FakeCatalogSource(.zdf)
    private let ard = FakeCatalogSource(.ard)
    private let wilma = CatalogItem(
        id: "page-video-ard-wilma-will-mehr-102", source: .zdf, kind: .video, title: "Wilma will mehr", channel: "ARD", durationSeconds: 5338
    )

    private nonisolated static func entry(
        _ channel: String, _ topic: String, _ title: String, _ seconds: Int?, day: Int = 0, address: String? = nil, hd: Bool = true
    ) -> MediathekShow {
        MediathekShow(
            id: "\(channel) \(title) \(day)", topic: topic, title: title, description: "Text", channel: channel, timestamp: 1_792_793_100 + day * 86_400,
            size: 0, duration: seconds, filmlisteTimestamp: 0, url_website: nil, url_video: address ?? "https://a.test/\(channel)-\(day).mp4",
            url_video_low: nil, url_video_hd: hd ? "https://a.test/\(channel)-\(day)-hd.mp4" : nil
        )
    }

    private nonisolated static let wilmas = [
        entry("MDR", "Wilma will mehr", "Wilma will mehr (Audiodeskription)", 5338),
        entry("MDR", "Wilma will mehr", "Wilma will mehr", 5338),
        entry("MDR", "Wilma will mehr", "Wilma will mehr (Englisch)", 5338)
    ]

    private func catalog(
        _ list: [MediathekShow] = wilmas, isForKids: Bool = false, country: String? = "DE", fails: Bool = false
    ) -> CatalogRepository {
        let requests = requests
        return CatalogRepository(
            sources: [ard, zdf], homeRowsStore: HomeRowsStore(directory: .temporaryDirectory.appending(path: UUID().uuidString)),
            channelFilter: { ChannelFilter(isForKids: isForKids) }, country: { country },
            searchClassicList: { request in
                await requests.add(request)
                if fails { throw URLError(.timedOut) }
                return list
            }
        )
    }

    // MARK: When it is used

    @Test func aVideoThatIsGonePlaysAndCanBeStored() async throws {
        zdf.videoError = HTTPClient.StatusError(statusCode: 404)
        let catalog = catalog()

        for show in [try await catalog.loadVideo(wilma), try await catalog.loadShows([wilma], choice: SourceChoice())[0]] {
            #expect(show.id == wilma.libraryId && show.title == "Wilma will mehr" && show.channel == "ARD")
            #expect(show.url_video == "https://a.test/MDR-0.mp4" && !show.downloadQualities.isEmpty)
        }
        // One request, the answer is kept
        let asked = await requests.all
        #expect(asked.count == 1)
        #expect(asked[0].duration_min == 5218 && asked[0].duration_max == 5458)
        let channels = asked[0].queries.filter { $0.fields == ["channel"] }.map(\.query)
        #expect(channels.contains("MDR") && channels.contains("ZDF") && !channels.contains("ARTE.DE"))
    }

    @Test func anAnswerWithoutAFileIsReplaced() async throws {
        zdf.hasNoFile = true
        #expect(try await catalog().loadVideo(wilma).url_video == "https://a.test/MDR-0.mp4")
    }

    @Test func nobodyIsAskedWhileABroadcasterHasTheVideo() async throws {
        zdf.videoError = URLError(.timedOut)
        var atArd = wilma
        atArd = CatalogItem(id: "ard", source: .ard, kind: .video, title: wilma.title, channel: "MDR", durationSeconds: 5338)
        #expect(try await catalog().loadShows([wilma, atArd], choice: SourceChoice()).map(\.id) == ["ard:ard"])
        #expect(await requests.all.isEmpty)
    }

    /// The original app has no such filter.
    @Test func anAdultProfileGetsWhatIsBlockedByTheTimeOfDay() async throws {
        for age in [12, 16, 18] {
            zdf.videoError = VideoBlockedError.age(rating: age)
            var item = wilma
            item.minimumAge = age
            let model = DetailsModel(item: item, catalog: catalog())
            await model.load(startedShows: [], choice: SourceChoice())
            #expect(model.video?.url_video == "https://a.test/MDR-0.mp4" && model.videoError == nil)
            // The rating stays on the page
            #expect(model.item.minimumAge == age && model.video?.minimumAge == age)
        }
    }

    // MARK: Borders

    @Test func aKidsProfileNeverGetsThere() async {
        for age in [nil, 12, 16, 18] {
            zdf.videoError = age.map { VideoBlockedError.age(rating: $0) } ?? URLError(.timedOut)
            var item = wilma
            item.minimumAge = age
            let catalog = catalog(isForKids: true)
            let asked = zdf.videoRequests
            await #expect(throws: (any Error).self) { try await catalog.loadVideo(item) }
            await #expect(throws: (any Error).self) { try await catalog.loadShows([item], choice: SourceChoice()) }
            // The age limit decides before the broadcaster is asked. Without a rating it is asked as before.
            #expect((zdf.videoRequests == asked) == (age != nil))
        }
        #expect(await requests.all.isEmpty)
    }

    @Test func blockedCountriesAndServersThatRestAreLeftAlone() async {
        let refusals: [any Error] = [
            VideoBlockedError.region, HTTPClient.StatusError(statusCode: 429), HTTPClient.StatusError(statusCode: 451),
            CatalogError.resting(.zdf), URLError(.cancelled)
        ]
        for error in refusals {
            zdf.videoError = error
            await #expect(throws: (any Error).self) { try await catalog().loadVideo(wilma) }
        }
        // The list of the broadcaster names countries, and nobody has answered whether it is blocked here
        zdf.videoError = URLError(.timedOut)
        var limited = wilma
        limited.countryLimit = CountryLimit(allowed: ["DE"])
        for country in ["US", nil] {
            await #expect(throws: (any Error).self) { try await catalog(country: country).loadVideo(limited) }
        }
        #expect(await requests.all.isEmpty)
        #expect(await (try? catalog().loadVideo(limited)) != nil)
    }

    @Test func withoutAMatchTheMessageOfTheBroadcasterStays() async {
        zdf.videoError = VideoBlockedError.age(availableFrom: "22:00")
        await #expect(throws: VideoBlockedError.age(availableFrom: "22:00")) { try await catalog([]).loadVideo(wilma) }

        // A list that does not answer is asked again the next time
        let failing = catalog(fails: true)
        for _ in 0..<2 {
            await #expect(throws: VideoBlockedError.age(availableFrom: "22:00")) { try await failing.loadVideo(wilma) }
        }
        #expect(await requests.all.count == 3)
    }

    // MARK: The same video

    private func best(_ item: CatalogItem, series: String? = nil, _ shows: [MediathekShow]) -> MediathekShow? {
        ClassicListMatch.best(for: [item], seriesTitle: series, in: shows)
    }

    @Test func filmsNeedTitleLengthBroadcasterAndAFile() {
        #expect(best(wilma, Self.wilmas)?.title == "Wilma will mehr")
        for wrong in [
            Self.entry("MDR", "Film", "Wilma will mehr", 5338 + 121), Self.entry("MDR", "Film", "Wilma will mehr", nil),
            Self.entry("ARTE", "Film", "Wilma will mehr", 5338), Self.entry("MDR", "Film", "Wilma will mehr als das", 5338),
            Self.entry("MDR", "Film in Gebärdensprache", "Wilma will mehr", 5338), Self.entry("Unbekannt", "Film", "Wilma will mehr", 5338),
            Self.entry("MDR", "Film", "Wilma will mehr", 5338, address: "http://a.test/1.mp4"),
            Self.entry("MDR", "Film", "Wilma will mehr", 5338, address: "https://a.test/1.m3u8")
        ] {
            #expect(best(wilma, [wrong]) == nil, "\(wrong.id) \(wrong.url_video)")
        }
        var unknownLength = wilma
        unknownLength.durationSeconds = nil
        #expect(best(unknownLength, Self.wilmas) == nil)
    }

    @Test func ofARepeatedFilmTheOwnChannelAndTheBetterFileCount() {
        let film = CatalogItem(id: "1", source: .ard, kind: .video, title: "Liebe nach Rezept", channel: "ARD", durationSeconds: 5280)
        let shows = [
            Self.entry("HR", "Filme", "Liebe nach Rezept", 5276, day: 3), Self.entry("ARD", "Filme", "Liebe nach Rezept", 5276, day: 1, hd: false),
            Self.entry("ARD", "Filme in der ARD", "Liebe nach Rezept", 5280)
        ]
        #expect(best(film, shows)?.url_video == "https://a.test/ARD-0.mp4")
    }

    @Test func showsWithTheSameTitleEveryDayOrWeekAreNotClear() {
        let short = CatalogItem(id: "1", source: .ard, kind: .video, title: "tagesschau in 100 Sekunden", channel: "ARD", durationSeconds: 125)
        #expect(best(short, [Self.entry("ARD", "tagesschau in 100 Sekunden", "tagesschau in 100 Sekunden", 125)]) == nil)

        let talk = CatalogItem(id: "1", source: .ard, kind: .video, title: "Der Talk", channel: "ARD", durationSeconds: 3600)
        #expect(best(talk, (0..<4).map { Self.entry("ARD", "Talk", "Der Talk", 3600, day: $0 * 7) }) == nil)
        #expect(best(talk, series: "Der Talk", [Self.entry("ARD", "Der Talk", "Der Talk", 3600)]) == nil)
    }

    private func episode(_ title: String, _ series: String, number: Int?, season: String? = nil, seconds: Int, channel: String = "MDR") -> CatalogItem {
        CatalogItem(
            id: "1", source: .ard, kind: .video, title: title, subtitle: series, channel: channel, durationSeconds: seconds,
            seriesId: "ard:s", seasonTitle: season, episodeNumber: number
        )
    }

    @Test func episodesNeedTheirNumberAndTheirSeries() {
        let list = [
            Self.entry("MDR", "Charité", "Folge 18: Herzflimmern (S03/E06) (Audiodeskription)", 2914),
            Self.entry("MDR", "Charité", "Folge 18: Herzflimmern (S03/E06)", 2914)
        ]
        #expect(best(episode("Folge 18: Herzflimmern (S03/E06)", "Charité", number: 18, seconds: 2914), series: "Charité", list)?.title == list[1].title)
        #expect(best(episode("Folge 18: Herzflimmern", "Charité", number: 6, season: "Staffel 3", seconds: 2914), series: "Charité", list) != nil)
        #expect(best(episode("Folge 18: Herzflimmern", "Charité", number: 6, season: "Staffel 2", seconds: 2914), series: "Charité", list) == nil)
        #expect(best(episode("Folge 18: Herzflimmern", "Charité", number: 5, seconds: 2914), series: "Charité", list) == nil)
        #expect(best(episode("Folge 18: Herzflimmern", "Charité", number: nil, seconds: 2914), series: "Charité", list) == nil)
        // "Folge 1" is in every series
        let first = [Self.entry("MDR", "Andere Serie", "Folge 1 (S01/E01)", 2914)]
        #expect(best(episode("Folge 1", "Charité", number: 1, seconds: 2914), series: "Charité", first) == nil)
        #expect(best(episode("Folge 1", "", number: 1, seconds: 2914), series: nil, first) == nil)
    }

    /// Daily series are only called "Folge 4681" in the list, and in the catalog their number counts from the season.
    @Test func aBareEpisodeNumberIsEnoughIfOnlyOneVideoHasIt() {
        let series = "Sturm der Liebe"
        let item = episode("Folge 4681", series, number: 12, season: "Staffel 21", seconds: 2913, channel: "ARD")
        let entry = Self.entry("ARD", series, "Folge 4681", 2913)
        #expect(best(item, series: series, [entry, Self.entry("ARD", series, "Folge 4680", 2913, day: -1)])?.id == entry.id)
        // The same broadcast at another channel
        #expect(best(item, series: series, [Self.entry("MDR", series, "Folge 4681", 2913), entry])?.id == entry.id)
        for wrong in [
            Self.entry("ARD", series, "Folge 4681", 2913 + 121), Self.entry("ARD", series, "Folge 4681 (S21/E13)", 2913),
            Self.entry("ARD", series, "Folge 4681 (Audiodeskription)", 2913), Self.entry("ARD", "\(series) - Backstage", "Folge 4681", 2913)
        ] {
            #expect(best(item, series: series, [wrong]) == nil, "\(wrong.topic) \(wrong.title)")
        }
    }

    @Test func aBareEpisodeNumberOfSeveralVideosIsNotClear() {
        let item = episode("Folge 3", "Charité", number: 3, seconds: 2914)
        let first = Self.entry("ARD", "Charité", "Folge 3", 2914)
        #expect(best(item, series: "Charité", [first])?.id == first.id)
        for other in [
            Self.entry("ARD", "Charité", "Folge 3", 2880), Self.entry("ARD", "Charité", "Folge 3", 2914, day: 365),
            Self.entry("MDR", "Charité", "Charité - Folge 3", 2900)
        ] {
            #expect(best(item, series: "Charité", [first, other]) == nil, "\(other.id)")
        }
    }

    @Test func aDateInTheTitleIsEnoughForAnEpisode() {
        let list = [
            Self.entry("WDR", "Die Sendung mit der Maus", "Die Sendung mit der Maus vom 20.12.2026 (Gebärdensprache)", 1710),
            Self.entry("WDR", "Die Sendung mit der Maus", "Die Sendung mit der Maus vom 20.12.2026", 1710),
            Self.entry("WDR", "Die Sendung mit der Maus", "Die Sendung mit der Maus vom 13.12.2026", 1710)
        ]
        let mouse = "Die Sendung mit der Maus"
        #expect(best(episode("\(mouse) vom 20.12.2026", mouse, number: nil, seconds: 1710, channel: "WDR"), series: mouse, list)?.title == list[1].title)
        #expect(best(episode("\(mouse) vom 06.12.2026", mouse, number: nil, seconds: 1710, channel: "WDR"), series: mouse, list) == nil)
    }

    @Test func theSearchUsesTheSeriesWhenTheTitleSaysNothing() {
        func query(_ item: CatalogItem, _ series: String?) -> String? {
            ClassicListMatch.request(for: [item], seriesTitle: series)?.queries.first?.query
        }
        #expect(query(episode("Folge 18: Herzflimmern (S03/E06)", "Charité", number: 6, seconds: 2914), "Charité") == "Folge 18: Herzflimmern")
        #expect(query(episode("Folge 3", "Charité", number: 3, seconds: 2914), "Charité") == "Charité Folge 3")
        // The list answers with 100 of all the videos of a daily series
        #expect(query(episode("Folge 4681", "Sturm der Liebe", number: 12, seconds: 2913), "Sturm der Liebe") == "Sturm der Liebe Folge 4681")
    }
}

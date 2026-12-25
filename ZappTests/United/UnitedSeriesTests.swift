import Foundation
import Testing
@testable import Zapp

/// Titles, numbers and lengths as ARD, ZDF and ARTE delivered them on 24 December 2026.
@MainActor
struct UnitedSeriesTests {
    private func episode(_ title: String, _ number: Int?, _ seconds: Int?, _ source: Broadcaster, id: String? = nil) -> Episode {
        let item = CatalogItem(id: id ?? title, source: source, kind: .video, title: title, durationSeconds: seconds)
        return Episode(item: item, number: number)
    }

    private func series(_ title: String, _ source: Broadcaster, _ seasons: [(String, [Episode])]) -> SeriesDetails {
        SeriesDetails(
            item: CatalogItem(id: title, source: source, kind: .series, title: title),
            seasons: seasons.map { Season(title: $0.0, page: EpisodePage(episodes: $0.1)) }
        )
    }

    private func westendGirl() -> [SeriesDetails] {
        [
            series("Westend Girl", .ard, [("Staffel 1", [
                episode("Happy Birthday (1/6)", nil, 2581, .ard), episode("Shibuya Dreams (2/6)", nil, 2789, .ard)
            ])]),
            series("Westend Girl", .arte, [("Westend Girl", [
                episode("Happy Birthday", 1, 2581, .arte), episode("Shibuya Dreams", 2, 2790, .arte), episode("Underwater", 3, 2611, .arte)
            ])])
        ]
    }

    @Test func episodesOfTwoBroadcastersAppearOnceAndTheMissingOneIsAdded() {
        let offers = westendGirl()
        let united = UnitedSeries(offers: offers)

        #expect(UnitedSeries.isSame(offers[0], offers[1]))
        #expect(united.seasons.count == 1)
        #expect(united.seasons[0].episodes.map(\.number) == [1, 2, 3])
        #expect(united.seasons[0].episodes.map { $0.offers.map(\.item.source) } == [[.ard, .arte], [.ard, .arte], [.arte]])
    }

    @Test func sameTitleWithOtherEpisodesStaysApart() {
        let zdf = series("Die Welt von morgen", .ard, [("Die Welt von morgen", [
            episode("Die Zukunft des Verkehrs – Nie wieder Stau?", nil, 2621, .ard)
        ])])
        let arte = series("Die Welt von morgen", .arte, [("Die Welt von morgen", [
            episode("Die Geschichte von NTM und DJ Dee Nasty", 1, 2647, .arte)
        ])])

        #expect(!UnitedSeries.isSame(zdf, arte))
    }

    @Test func episodesWithoutOwnTitleNeedNumberAndLength() {
        func northAndSouth(_ source: Broadcaster, _ title: String, seconds: Int) -> SeriesDetails {
            series("North and South", source, [(title, [episode("North and South (1/4)", 1, seconds, source)])])
        }
        let ard = northAndSouth(.ard, "Staffel 1", seconds: 3096)

        #expect(UnitedSeries.isSame(ard, northAndSouth(.arte, "North and South", seconds: 3096)))
        #expect(!UnitedSeries.isSame(ard, northAndSouth(.arte, "North and South", seconds: 2400)))
    }

    @Test func otherNumbersForTheSameEpisodesDoNotMixThemUp() {
        // The second broadcaster counts without the pilot, all episodes have nearly the same length
        let first = series("Krimi", .ard, [("Staffel 1", [
            episode("Pilot", 1, 2700, .ard), episode("Der Fund", 2, 2710, .ard), episode("Die Spur", 3, 2705, .ard)
        ])])
        let second = series("Krimi", .zdf, [("Staffel 1", [
            episode("Der Fund", 1, 2700, .zdf), episode("Die Spur", 2, 2700, .zdf)
        ])])

        let episodes = UnitedSeries(offers: [first, second]).seasons[0].episodes

        #expect(episodes.map { $0.offers.map(\.item.title) } == [["Pilot"], ["Der Fund", "Der Fund"], ["Die Spur", "Die Spur"]])
    }

    @Test func partsWithTheSameTitleStaySeparate() {
        func parts(_ source: Broadcaster) -> SeriesDetails {
            series("Mord im Mittsommer", source, [("Mord im Mittsommer - Staffel 1", [
                episode("Fall 1: Tod im Fischernetz", 2, 2633, source, id: "2"), episode("Fall 1: Tod im Fischernetz", 3, 2661, source, id: "3")
            ])])
        }
        let episodes = UnitedSeries(offers: [parts(.arte), parts(.ard)]).seasons[0].episodes

        #expect(episodes.map { $0.offers.map(\.item.id) } == [["2", "2"], ["3", "3"]])
    }

    @Test func aSeasonThatOnlyOneBroadcasterHasIsInItsPlace() {
        let ard = series("Hungry", .ard, [("Staffel 1", [episode("Trigger", 2, 1075, .ard)]), ("Staffel 3", [episode("Ende", 1, 900, .ard)])])
        let arte = series("Hungry", .arte, [("Hungry - Staffel 1", [episode("Trigger", 2, 1071, .arte)]), ("Hungry - Staffel 2", [episode("Hangry", 2, 1197, .arte)])])

        let united = UnitedSeries(offers: [ard, arte])

        #expect(united.seasons.map(\.title) == ["Staffel 1", "Hungry - Staffel 2", "Staffel 3"])
        #expect(united.seasons.map(\.episodes.count) == [1, 1, 1])
    }

    @Test func openPagesOfAllBroadcastersAreKnown() {
        func open(_ source: Broadcaster) -> SeriesDetails {
            SeriesDetails(item: CatalogItem(id: "s", source: source, kind: .series, title: "S"), seasons: [Season(title: "Staffel 1", firstPage: "\(source)")])
        }
        #expect(UnitedSeries(offers: [open(.ard), open(.zdf)]).seasons[0].nextPages.map(\.address) == ["ard", "zdf"])
    }

    // MARK: - Progress

    private func watched(_ libraryId: String, share: Double, daysAgo: Double = 0) -> PersistedMediathekShow {
        let show = TestShow.make(id: libraryId)
        var persisted = PersistedMediathekShow(id: 1, apiId: libraryId, show: show, createdAt: Date(), updatedAt: Date())
        persisted.playbackPosition = share * 1000
        persisted.videoDuration = 1000
        persisted.lastPlayedBackAt = Date(timeIntervalSinceNow: -daysAgo * 86_400)
        return persisted
    }

    @Test func progressCountsWhoeverPlayedTheEpisode() {
        let united = UnitedSeries(offers: westendGirl())

        #expect(united.nextEpisode(startedShows: []) == nil)
        #expect(united.nextEpisode(startedShows: [watched("arte:Shibuya Dreams", share: 0.4)]) == .episode(season: 0, episode: 1))
        #expect(united.nextEpisode(startedShows: [
            watched("arte:Happy Birthday", share: 0.3, daysAgo: 2), watched("ard:Shibuya Dreams (2/6)", share: 1)
        ]) == .episode(season: 0, episode: 2))
        #expect(united.nextEpisode(startedShows: [watched("arte:Underwater", share: 1)]) == nil)
    }

    @Test func theNextSeasonIsAskedForWhenItIsNotLoaded() {
        let loaded = Season(title: "Staffel 1", page: EpisodePage(episodes: [episode("Ende", 1, 900, .zdf)]))
        let item = CatalogItem(id: "s", source: .zdf, kind: .series, title: "S")
        let united = UnitedSeries(offers: [SeriesDetails(item: item, seasons: [loaded, Season(title: "Staffel 2", firstPage: "1|")])])

        #expect(united.nextEpisode(startedShows: [watched("zdf:Ende", share: 1)]) == .unknown(season: 1))
    }

    // MARK: - Who plays

    private func answer(_ source: Broadcaster, language: String = "deu", hd: Bool = true, channel: String? = nil) -> MediathekShow {
        var show = TestShow.make(id: "\(source.rawValue):1")
        show.channel = channel ?? source.name
        show.url_video_hd = hd ? "https://example.org/hd.mp4" : nil
        show.url_hls = nil
        show.versions = [VideoVersion(label: language, language: language)]
        return show
    }

    @Test func choiceThenLanguageThenQualityThenOrderOfTheUser() {
        func first(_ shows: [MediathekShow], _ choice: SourceChoice) -> String? { choice.sorted(shows).first?.id }
        let order: [Broadcaster] = [.zdf, .ard, .arte]

        #expect(first([answer(.ard), answer(.zdf)], SourceChoice(order: order)) == "zdf:1")
        #expect(first([answer(.ard), answer(.zdf, hd: false)], SourceChoice(order: order)) == "ard:1")
        #expect(first([answer(.zdf, channel: "ARD"), answer(.ard, hd: false)], SourceChoice(order: order)) == "ard:1")
        #expect(first([answer(.zdf, channel: "MDR"), answer(.ard, channel: "MDR")], SourceChoice(order: order)) == "ard:1")
        #expect(first([answer(.ard, channel: "3sat"), answer(.zdf, channel: "3sat")], SourceChoice(order: [.ard, .zdf])) == "zdf:1")
        #expect(first([answer(.zdf, channel: "ARD"), answer(.ard)], SourceChoice(chosen: .zdf, order: order)) == "zdf:1")
        #expect(first([answer(.zdf, channel: "ARD"), answer(.ard, language: "fr")], SourceChoice(order: order)) == "zdf:1")
        #expect(first([answer(.zdf), answer(.arte, language: "fr", hd: false)], SourceChoice(preferredAudio: .original, order: order)) == "arte:1")
        #expect(first([answer(.zdf), answer(.ard, hd: false)], SourceChoice(chosen: .ard, order: order)) == "ard:1")
        #expect(first([answer(.zdf)], SourceChoice(chosen: .ard, order: order)) == "zdf:1")
    }

    @Test func choiceIsKeptForTheSeriesAtEveryBroadcaster() throws {
        let defaults = try #require(UserDefaults(suiteName: "UnitedSeriesTests"))
        defer { defaults.removePersistentDomain(forName: "UnitedSeriesTests") }
        SourceChoiceStore(defaults: defaults).choose(.arte, for: westendGirl()[0].item)

        let store = SourceChoiceStore(defaults: defaults)
        #expect(store.choice(for: westendGirl()[1].item) == .arte)
        #expect(store.choice(for: CatalogItem(id: "x", source: .ard, kind: .series, title: "Blood")) == nil)
    }
}

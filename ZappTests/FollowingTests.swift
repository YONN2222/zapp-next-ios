import Foundation
import Testing
@testable import Zapp

@MainActor
struct FollowingTests {
    private let series = CatalogItem(id: "serie", source: .ard, kind: .series, title: "Tatort")

    private func episode(_ number: Int) -> Episode {
        Episode(item: CatalogItem(id: "e\(number)", source: .ard, kind: .video, title: "Titel \(number)"), number: number)
    }

    @Test func onlyWhatAppearsLaterIsNew() {
        var followed = FollowedSeries(item: series)
        #expect(followed.update(with: ["a", "b"], isNewestFirst: false).isEmpty)
        #expect(followed.update(with: ["a", "b", "c"], isNewestFirst: false) == ["c"])
        // A list that could not be loaded completely must not make everything new the next time
        #expect(followed.update(with: [], isNewestFirst: false).isEmpty)
        #expect(followed.update(with: ["a", "b", "c"], isNewestFirst: false).isEmpty)
    }

    @Test func oldEpisodesThatMoveUpAreNotNew() {
        var followed = FollowedSeries(item: series, knownIds: ["5", "4", "3"])
        #expect(followed.update(with: ["6", "5", "3", "2"], isNewestFirst: true) == ["6"])
    }

    @Test func theNewestSeasonIsLoadedToItsEnd() async throws {
        let source = FakeCatalogSource(.ard)
        source.seasons = [
            Season(title: "Staffel 1", page: EpisodePage(episodes: [episode(1)])),
            Season(title: "Staffel 2", firstPage: "first"),
            Season(title: "Extras", page: EpisodePage(episodes: [episode(9)]))
        ]
        source.episodePages = [
            "first": EpisodePage(episodes: [episode(2)], nextPage: "second"),
            "second": EpisodePage(episodes: [episode(3)])
        ]
        let list = try await CatalogRepository(sources: [source]).loadNewestSeason(of: series)
        #expect(list.episodes.map(\.item.id) == ["e2", "e3"])
        #expect(!list.isNewestFirst)
    }

    @Test func aSeriesIsFollowedOnceAndStaysUnfollowed() {
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let store = FollowStore(storage: defaults)
        store.follow(series)
        // The same series of another broadcaster
        store.follow(CatalogItem(id: "copy", source: .arte, kind: .series, title: "Tatort"))
        #expect(FollowStore(storage: defaults).series.map(\.id) == ["ard:serie"])

        // A check that was running while the user tapped
        let checked = store.series[0]
        store.unfollow(checked.id)
        store.save(checked)
        #expect(store.series.isEmpty)
    }
}

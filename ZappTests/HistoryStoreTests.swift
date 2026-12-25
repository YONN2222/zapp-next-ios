import Foundation
import Testing
@testable import Zapp

@MainActor
struct HistoryStoreTests {
    private let defaults = UserDefaults(suiteName: UUID().uuidString)!
    private let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    private let settings: AppSettings
    private let begin = Date(timeIntervalSince1970: 1_800_000_000)

    init() throws {
        settings = AppSettings(profile: defaults)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    private func makeStore() -> HistoryStore {
        HistoryStore(settings: settings, storage: defaults, folder: folder)
    }

    /// Reports like the player, four times a second.
    private func play(_ id: String, in store: HistoryStore, from start: TimeInterval, seconds: Int, position: TimeInterval = 0) {
        let show = TestShow.make(id: id)
        for step in 0...(seconds * 4) {
            let time = Double(step) / 4
            store.playing(show, position: position + time, duration: 1000, now: begin + start + time)
        }
    }

    @Test func pausesAndJumpsDoNotCount() {
        let store = makeStore()
        play("a", in: store, from: 0, seconds: 60)
        // Ten minutes of pause, then on with the last minute
        play("a", in: store, from: 660, seconds: 60, position: 940)
        store.save()

        #expect(store.entries.count == 1)
        #expect(store.entries.first?.playedSeconds == 120)
        #expect(store.entries.first?.start == begin)
        #expect(store.entries.first?.end == begin + 720)
        #expect(store.entries.first?.isFinished == true)
    }

    @Test func anotherShowOrALongBreakIsANewEntryAndAGlimpseIsNone() {
        let store = makeStore()
        play("a", in: store, from: 0, seconds: 40)
        play("glimpse", in: store, from: 50, seconds: 10)
        play("b", in: store, from: 70, seconds: 40)
        play("b", in: store, from: 110 + 31 * 60, seconds: 40)
        store.save()

        #expect(store.entries.map(\.showId) == ["b", "b", "a"])
        #expect(store.entries.map(\.playedSeconds) == [40, 40, 40])
    }

    @Test func whatChangesWhileArrivalsArePreparedStays() async throws {
        let store = makeStore()
        store.add([HistoryEntry(show: TestShow.make(id: "old"), start: begin)])
        let arrived = [HistoryEntry(show: TestShow.make(id: "arrived"), start: begin + 60)]
        try await store.prepare(arrived, removing: [store.entries[0].id.uuidString])
        store.add([HistoryEntry(show: TestShow.make(id: "added"), start: begin + 120)])
        store.bring(arrived, removing: [])

        #expect(store.entries.map(\.showId) == ["added", "arrived", "old"])
        let next = makeStore()
        try await next.load()
        #expect(next.entries == store.entries)
    }

    @Test func historySurvivesTheEndOfTheAppAndGoesOnAfterwards() {
        let store = makeStore()
        play("a", in: store, from: 0, seconds: 40)
        play("b", in: store, from: 60, seconds: 40)
        store.save()

        let restarted = makeStore()
        #expect(restarted.entries == store.entries)
        play("b", in: restarted, from: 120, seconds: 40)
        restarted.save()
        #expect(makeStore().entries.map(\.playedSeconds) == [80, 40])
    }

    @Test func switchedOffHistoryKeepsTheOldEntriesAndGetsNoNewOnes() {
        let store = makeStore()
        play("a", in: store, from: 0, seconds: 40)
        store.save()
        settings.remembersHistory = false
        play("b", in: store, from: 60, seconds: 40)
        store.save()

        #expect(makeStore().entries.map(\.showId) == ["a"])
    }

    @Test func removedEntryDoesNotComeBackWhileItPlays() throws {
        let store = makeStore()
        play("a", in: store, from: 0, seconds: 40)
        play("b", in: store, from: 60, seconds: 40)
        store.save()
        store.remove([try #require(store.entries.first?.id)])
        play("b", in: store, from: 101, seconds: 35)
        store.save()

        #expect(makeStore().entries.map(\.playedSeconds) == [35, 40])
        store.removeAll()
        store.save()
        #expect(makeStore().entries.isEmpty)
    }

    @Test func seriesOfAnEpisodeIsKnown() {
        var episode = TestShow.make(id: "ard:1", topic: "Tatort")
        episode.seriesId = "ard:tatort"
        let film = TestShow.make(id: "ard:2", topic: "Drama")
        let classicEpisode = TestShow.make(id: "x", topic: "Tatort")

        #expect(HistoryEntry(show: episode, start: begin).seriesTitle == "Tatort")
        #expect(HistoryEntry(show: film, start: begin).seriesTitle == nil)
        #expect(HistoryEntry(show: classicEpisode, start: begin).seriesTitle == "Tatort")
        #expect(HistoryEntry(show: classicEpisode, start: begin).show.videoUrl == classicEpisode.videoUrl)
    }
}

@MainActor
struct WatchedByHandTests {
    private let defaults = UserDefaults(suiteName: UUID().uuidString)!
    private let episodes = (1...600).map { number in
        CatalogItem(id: "\(number)", source: .ard, kind: .video, title: "Folge \(number)", seriesId: "ard:serie")
    }

    private func makeLibrary() -> MediathekRepository {
        MediathekRepository(profileId: "test", storage: defaults, downloadStore: DownloadStore(defaults: defaults))
    }

    @Test func wholeSeasonIsWatchedWithItsLastEpisodeLastAndKeepsStartedShows() {
        let library = makeLibrary()
        library.savePlaybackPosition(show: TestShow.make(id: "open"), position: 10, duration: 100)
        library.savePlaybackPosition(show: MediathekShow(item: episodes[0]), position: 10, duration: 100)

        library.markWatched(episodes)

        let saved = makeLibrary()
        #expect(saved.startedShows.first?.apiId == "ard:600")
        #expect(saved.startedShows.first?.show.catalogItem?.seriesId == "ard:serie")
        #expect(saved.startedShows.count == 501)
        #expect(saved.continueWatching.map(\.apiId) == ["open"])
    }

    @Test func notWatchedForgetsThePosition() {
        let library = makeLibrary()
        library.markWatched(Array(episodes.prefix(2)))
        library.markUnwatched([episodes[1]])

        #expect(library.startedShows.map(\.apiId) == ["ard:1"])
        #expect(library.startedShows.first?.isFinished == true)
    }
}

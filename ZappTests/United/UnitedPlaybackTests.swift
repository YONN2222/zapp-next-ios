import Foundation
import Testing
@testable import Zapp

@MainActor
struct UnitedPlaybackTests {
    private let ard = FakeCatalogSource(.ard)
    private let arte = FakeCatalogSource(.arte)
    private let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)

    private func catalog() throws -> CatalogRepository {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return CatalogRepository(
            sources: [ard, arte], homeRowsStore: HomeRowsStore(directory: folder),
            offerCache: DailyItemCache(file: folder.appending(path: "offers.json"))
        )
    }

    private func item(_ title: String, _ source: Broadcaster, _ kind: CatalogItemKind = .video) -> CatalogItem {
        CatalogItem(id: title, source: source, kind: kind, title: title, durationSeconds: 1000)
    }

    private func season(_ source: Broadcaster, _ titles: [String]) -> Season {
        Season(title: "Staffel 1", page: EpisodePage(episodes: titles.enumerated().map { index, title in
            Episode(item: item(title, source), number: index + 1)
        }))
    }

    private func episode(_ title: String, _ source: Broadcaster) -> CatalogItem {
        var episode = item(title, source)
        episode.seriesId = "\(source.rawValue):Jossi"
        episode.seasonTitle = "Staffel 1"
        return episode
    }

    private func fillBoth() {
        ard.seasons = [season(.ard, ["Die Lüge", "Der Nachweis"])]
        arte.seasons = [season(.arte, ["Die Lüge", "Der Nachweis", "Kosher Kroshka"])]
        arte.results = [item("Jossi", .arte, .series)]
    }

    @Test func theNextEpisodeKnowsEverybodyWhoOffersIt() async throws {
        fillBoth()
        let catalog = try catalog()
        _ = try await catalog.loadSeries(item("Jossi", .ard, .series))

        let found = try await catalog.loadSurroundings(of: episode("Die Lüge", .ard))

        #expect(found.offers.map(\.source) == [.ard, .arte])
        #expect(found.next?.number == 2)
        #expect(found.next?.offers.map(\.item.source) == [.ard, .arte])
    }

    @Test func anotherBroadcasterGoesOnWhereThisOneEnds() async throws {
        fillBoth()
        let catalog = try catalog()
        _ = try await catalog.loadSeries(item("Jossi", .ard, .series))

        let found = try await catalog.loadSurroundings(of: episode("Der Nachweis", .ard))

        #expect(found.next?.offers.map(\.item.libraryId) == ["arte:Kosher Kroshka"])
    }

    @Test func aBrokenVideoGoesOnAtTheNextBroadcasterWithItsProgress() async throws {
        let library = MediathekRepository.shared
        let first = CatalogItem(id: UUID().uuidString, source: .ard, kind: .video, title: "Film")
        let second = CatalogItem(id: UUID().uuidString, source: .arte, kind: .video, title: "Film")
        defer { [first, second].forEach { library.removeContinueWatching(apiId: $0.libraryId) } }
        library.savePlaybackPosition(show: TestShow.make(id: first.libraryId), position: 300, duration: 1000)
        let replacement = Replacement(playing: first.libraryId, offers: [first], choice: SourceChoice(), catalog: try catalog())
        #expect(!replacement.hasOther)
        #expect(await replacement.next() == nil)

        replacement.add([first, second])
        #expect(replacement.hasOther)
        #expect(await replacement.next()?.id == second.libraryId)
        #expect(library.playbackPosition(for: second.libraryId) == 300)
        #expect(library.playbackPosition(for: first.libraryId) == nil)
        #expect(await replacement.next() == nil)

        // Trying again asks everybody once more
        arte.videoError = VideoBlockedError.region
        #expect(await replacement.fresh()?.id == first.libraryId)
        #expect(library.playbackPosition(for: first.libraryId) == 300)
    }
}

extension PlayerTests {
    @MainActor
    struct ReplacementTests {
        @Test func tryingAgainAsksForAFreshAddressAndKeepsThePosition() async throws {
            let item = CatalogItem(id: UUID().uuidString, source: .ard, kind: .video, title: "Film")
            let catalog = CatalogRepository(sources: [FakeCatalogSource(.ard)])
            let player = VideoPlayerManager()
            defer { player.close() }
            player.open(.show(TestShow.make(id: item.libraryId, address: "https://silent.test/expired.mp4")))
            player.replacement = Replacement(playing: item.libraryId, offers: [item], choice: SourceChoice(), catalog: catalog)
            player.currentTime = 300

            player.retry()
            #expect(player.phase == .loading && player.isPlaying)
            for _ in 0..<100 where player.source?.show?.url_video.contains("expired") == true {
                try await Task.sleep(for: .milliseconds(20))
            }

            #expect(player.source?.show?.url_video == "https://example.org/video.mp4")
            #expect(player.currentTime == 300)
        }
    }
}

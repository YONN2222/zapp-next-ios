import Foundation
import Testing
@testable import Zapp

@MainActor
@Suite(.serialized)
struct SeriesCheckerTests {
    @Test func aBroadcasterThatIsOffIsNotAskedForNewEpisodes() async throws {
        let session = ProfileStore.shared.session
        let before = session.settings.sources
        let item = CatalogItem(id: UUID().uuidString, source: .phoenix, kind: .series, title: "Serie")
        defer {
            session.settings.sources = before
            session.following.unfollow(item.libraryId)
        }
        let phoenix = FakeCatalogSource(.phoenix)
        phoenix.seasons = [Season(title: "Staffel 1", page: EpisodePage(episodes: [
            Episode(item: CatalogItem(id: "1", source: .phoenix, kind: .video, title: "Folge 1"), number: 1)
        ]))]
        let checker = SeriesChecker()
        checker.catalog = CatalogRepository(
            sources: [phoenix], homeRowsStore: HomeRowsStore(directory: .temporaryDirectory.appending(path: UUID().uuidString))
        )

        session.settings.sources = Arrangement(rawValue: before.rawValue + "\n-phoenix")
        session.following.follow(item)
        await checker.checkAll()
        #expect(phoenix.seriesRequests == 0)

        // What appeared meanwhile is found when it is on again
        session.settings.sources = before
        await checker.checkAll()
        #expect(phoenix.seriesRequests > 0)
        #expect(session.following.find(item)?.knownIds == ["phoenix:1"])
    }
}

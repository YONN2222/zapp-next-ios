import Foundation
import Testing
@testable import Zapp

/// Fails when it is asked on the main thread.
private nonisolated struct ThreadCheckingSource: CatalogSource {
    nonisolated struct OnMainThread: Error {}

    let broadcaster = Broadcaster.ard

    private func check() throws {
        if pthread_main_np() != 0 { throw OnMainThread() }
    }

    func loadPage(_ page: CatalogPage) async throws -> [CatalogRow] {
        try check()
        return [CatalogRow(id: "a", title: "a", items: ["a", "b", "c"].map { CatalogItem(id: $0, source: .ard, kind: .video, title: $0) })]
    }

    func loadSeries(_ item: CatalogItem) async throws -> SeriesDetails {
        try check()
        return SeriesDetails(item: item, seasons: [Season(title: "Staffel 1", firstPage: "1")])
    }

    func loadEpisodes(of item: CatalogItem, page: String) async throws -> EpisodePage {
        try check()
        return EpisodePage(episodes: [])
    }

    func loadVideo(_ item: CatalogItem) async throws -> MediathekShow {
        try check()
        return TestShow.make(id: item.id)
    }

    func search(_ query: String) async throws -> [CatalogItem] {
        try check()
        return []
    }
}

@MainActor
struct BackgroundLoadingTests {
    @Test func sourcesNeverRunOnTheMainThread() async throws {
        let repository = CatalogRepository(sources: [ThreadCheckingSource()])
        let item = CatalogItem(id: "a", source: .ard, kind: .series, title: "a")

        _ = try await repository.loadPage(.films)
        _ = try await repository.loadMoreEpisodes(of: item, seasonIndex: 0)
        _ = try await repository.loadVideo(item)
        _ = try await repository.search("a")
    }
}

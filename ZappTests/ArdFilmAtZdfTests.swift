import Foundation
import Testing
@testable import Zapp

/// "Inferno der Flammen" of ARD, opened from a row of ZDF. The large search of ARD does not have it among the first results.
@MainActor
struct ArdFilmAtZdfTests {
    private let zdf = FakeCatalogSource(.zdf)

    private let ardClient = HTTPClient { request in
        let path = request.url!.path()
        if path.contains("/item/") { return try Fixture.data("ard-item-episode") }
        return try Fixture.data(path.contains("/search-system/") ? "ard-search-title" : "ard-search-vod")
    }

    private func filmAtZdf() throws -> CatalogItem {
        let json = """
        {"__typename":"MovieSmartCollection","canonical":"inferno-der-flammen-movie-100","title":"Inferno der Flammen",
         "teaser":{"title":"Inferno der Flammen"},"contentOwner":{"title":"ARD"},
         "video":{"canonical":"inferno-der-flammen-100","title":"Inferno der Flammen","contentOwner":{"title":"ARD"},
          "currentMedia":{"nodes":[{"vodMediaType":"DEFAULT","duration":5214}]}}}
        """
        return try #require(ZdfTeaserMapping.item(try JSONDecoder().decode(ZdfTeaser.self, from: Data(json.utf8))))
    }

    @Test(arguments: [[], [Broadcaster.zdf, .ard]])
    func theFilesOfArdPlayAndCanBeStored(order: [Broadcaster]) async throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        let film = try filmAtZdf()
        #expect(film.isCopy)
        let model = DetailsModel(item: film, catalog: CatalogRepository(
            sources: [ArdSource(client: ardClient), zdf], homeRowsStore: HomeRowsStore(directory: folder),
            offerCache: DailyItemCache(file: folder.appending(path: "offers.json"), now: { Date() })
        ))

        await model.load(startedShows: [], choice: SourceChoice(order: order))

        #expect(model.offers.map(\.source) == [.zdf, .ard])
        #expect(model.playingSource == .ard)
        #expect(model.downloadableVideo?.id.hasPrefix("ard:") == true)
    }
}

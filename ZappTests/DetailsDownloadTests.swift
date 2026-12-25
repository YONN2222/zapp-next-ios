import Foundation
import Testing
@testable import Zapp

/// A film of two broadcasters, only ARD has something to store.
@MainActor
struct DetailsDownloadTests {
    private let ard = FakeCatalogSource(.ard)
    private let zdf = FakeCatalogSource(.zdf)

    private func film(_ source: Broadcaster, seconds: Int) -> CatalogItem {
        CatalogItem(id: "film-\(source.rawValue)", source: source, kind: .video, title: "Inferno der Flammen", durationSeconds: seconds)
    }

    private func model(_ item: CatalogItem) -> DetailsModel {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        return DetailsModel(item: item, catalog: CatalogRepository(
            sources: [ard, zdf], homeRowsStore: HomeRowsStore(directory: folder),
            offerCache: DailyItemCache(file: folder.appending(path: "offers.json"), now: { Date() })
        ))
    }

    @Test(arguments: [Broadcaster.ard, .zdf])
    func whoHasAFileOffersTheDownloadWhoeverPlays(chosen: Broadcaster) async {
        ard.results = [film(.ard, seconds: 5214)]
        zdf.results = [film(.zdf, seconds: 5209)]
        zdf.hasNoFile = true

        for source in [Broadcaster.ard, .zdf] {
            let model = model(film(source, seconds: source == .ard ? 5214 : 5209))
            #expect(model.isLoading && !model.hasNoDownload && model.downloadableVideo == nil)

            await model.load(startedShows: [], choice: SourceChoice(chosen: chosen))

            #expect(model.offers.count == 2)
            #expect(model.playingSource == chosen)
            #expect(model.downloadableVideo?.id == "ard:film-ard")
            #expect(!model.hasNoDownload)
        }
    }

    @Test func nothingIsSaidBeforeAllHaveAnswered() async throws {
        ard.results = [film(.ard, seconds: 5214)]
        ard.delay = .milliseconds(400)
        zdf.hasNoFile = true
        let model = model(film(.zdf, seconds: 5209))

        let loading = Task { await model.load(startedShows: [], choice: SourceChoice()) }
        for _ in 0..<100 where model.video == nil { try await Task.sleep(for: .milliseconds(5)) }
        #expect(model.video != nil && model.downloadableVideo == nil)
        #expect(!model.hasNoDownload && model.isDownloadOpen)

        await loading.value
        #expect(model.downloadableVideo != nil && !model.hasNoDownload && !model.isDownloadOpen)
    }

    @Test func onlyIfNobodyHasAFileThePageSaysSo() async {
        zdf.hasNoFile = true
        let model = model(film(.zdf, seconds: 5209))

        await model.load(startedShows: [], choice: SourceChoice())

        #expect(model.hasNoDownload && !model.isDownloadOpen && model.downloadableVideo == nil && model.video != nil)
    }
}

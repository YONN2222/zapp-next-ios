import SwiftUI
import Testing
import UIKit
@testable import Zapp

/// A film loaded from ARD is also there on the page of ZDF, without internet and when the stored offers are too old.
@MainActor
@Suite(.serialized)
struct DownloadOfOtherBroadcasterTests {
    nonisolated final class Clock: @unchecked Sendable {
        var date = Date()
    }

    private let ard = FakeCatalogSource(.ard)
    private let zdf = FakeCatalogSource(.zdf)
    private let clock = Clock()
    private let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)

    /// A new one is the next start of the app.
    private func catalog() -> CatalogRepository {
        let clock = clock
        return CatalogRepository(
            sources: [ard, zdf], homeRowsStore: HomeRowsStore(directory: folder),
            offerCache: DailyItemCache(file: folder.appending(path: "offers.json"), now: { clock.date })
        )
    }

    private func openPage(of item: CatalogItem, in window: UIWindow) {
        let catalog = catalog()
        window.rootViewController = UIHostingController(rootView: DetailsView(item: item, catalog: catalog, onOpen: { _ in })
            .environmentObject(PlaybackStarter(catalog: catalog))
            .session(ProfileStore.shared.session))
        window.makeKeyAndVisible()
    }

    @Test(.enabled(if: BuildConfiguration.downloadsEnabled))
    func isFoundOnThePageOfEveryBroadcaster() async throws {
        let store = DownloadStore.shared
        let before = store.downloads
        let id = UUID().uuidString
        let file = URL.documentsDirectory.appending(path: "\(id).mp4")
        try Data().write(to: file)
        defer {
            store.saveDownloads(before)
            try? FileManager.default.removeItem(at: file)
        }
        var download = PersistedMediathekShow(show: TestShow.make(id: "ard:\(id)"))
        download.owners = [ProfileStore.shared.active.id]
        download.downloadedVideoPath = file.path
        download.downloadStatus = .completed
        store.saveDownloads([download])

        let atArd = CatalogItem(id: id, source: .ard, kind: .video, title: "Der Film", durationSeconds: 5214)
        let atZdf = CatalogItem(id: id, source: .zdf, kind: .video, title: "Der Film", durationSeconds: 5209)
        ard.results = [atArd]
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true }
        openPage(of: atZdf, in: window)
        try await wait { ProfileStore.shared.session.library.download(of: [atZdf.libraryId]) != nil }

        clock.date.addTimeInterval(24 * 3600 + 1)
        ard.error = URLError(.notConnectedToInternet)
        zdf.error = URLError(.notConnectedToInternet)
        let catalog = catalog()
        #expect(await catalog.offers(like: atZdf).isEmpty)
        #expect(ProfileStore.shared.session.library.download(of: [atZdf.libraryId])?.apiId == download.apiId)
        #expect(PlaybackStarter(catalog: catalog).download(of: atZdf.libraryId)?.localVideoURL == file)
        #expect(ProfileStore.shared.session.library.download(of: ["zdf:other"]) == nil)
    }
}

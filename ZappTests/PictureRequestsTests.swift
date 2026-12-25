import SwiftUI
import Testing
import UIKit
@testable import Zapp

/// Counts what the app asks every server for.
private actor CountingServer {
    private(set) var requests: [String: [URL]] = [:]
    private(set) var answered: Set<URL> = []
    private(set) var mostAtOnce: [String: Int] = [:]
    private var running: [String: Int] = [:]
    private let picture: Data

    init(picture: Data) {
        self.picture = picture
    }

    func answer(_ url: URL) async throws -> Data {
        let host = url.host() ?? ""
        requests[host, default: []].append(url)
        running[host, default: 0] += 1
        mostAtOnce[host] = max(mostAtOnce[host] ?? 0, running[host] ?? 0)
        defer { running[host]? -= 1 }
        try await Task.sleep(for: .milliseconds(120))
        answered.insert(url)
        return picture
    }

    var total: Int { requests.values.reduce(0) { $0 + $1.count } }

    /// Nothing is running, and nobody has asked for anything new for a while.
    func waitUntilQuiet() async throws {
        var before = -1
        while total != before || running.values.contains(where: { $0 > 0 }) {
            before = total
            try await Task.sleep(for: .milliseconds(700))
        }
    }
}

/// People in one household share an address, so a broadcaster must not get more requests than needed.
@MainActor
@Suite(.serialized)
struct PictureRequestsTests {
    private let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)

    /// With a title that home shows, for the first six numbers.
    private func row(_ number: Int, of source: Broadcaster, count: Int) -> CatalogRow {
        let items = (0..<count).map { index in
            var item = CatalogItem(id: "\(number)-\(index)", source: source, kind: .series, title: "\(source.name) \(number)-\(index)")
            item.landscapeImageUrl = URL(string: "https://\(source.rawValue).test/\(number)-\(index).jpg")
            return item
        }
        let keys = HomeFilter.shared.rules.rows
        let group = number <= keys.count ? RowGroups.shared.groups.first { $0.key == keys[number - 1] } : nil
        let title = group?.titles.sorted().first ?? "\(source.name) Reihe \(number)"
        return CatalogRow(id: "\(source.rawValue)-\(number)", title: title, items: items)
    }

    private func pages(in view: UIView) -> [UIScrollView] {
        view.subviews.flatMap { [$0 as? UIScrollView].compactMap { $0 } + pages(in: $0) }
    }

    private func isShown(_ row: CatalogRow, _ loader: PictureLoader) -> Bool {
        row.items.compactMap(\.landscapeImageUrl).contains { url in
            (1...40).contains { loader.inMemory(.image(url), pixelWidth: $0 * 100) != nil }
        }
    }

    private func scroll(_ window: UIWindow, by distance: CGFloat, _ server: CountingServer) async throws {
        let page = pages(in: window)
            .filter { $0.bounds.height > 400 && $0.convert($0.bounds, to: window).intersects(window.bounds) }
            .max { $0.contentSize.height < $1.contentSize.height }
        if let page { page.setContentOffset(CGPoint(x: 0, y: page.contentOffset.y + distance), animated: false) }
        try await server.waitUntilQuiet()
    }

    private func openApp(_ catalog: CatalogRepository, _ loader: PictureLoader) throws -> UIWindow {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: MainView(catalog: catalog)
            .session(ProfileStore.shared.session)
            .environmentObject(ProfileStore.shared)
            .environmentObject(PlaybackStarter(catalog: catalog))
            .environmentObject(NetworkMonitor.shared)
            .environmentObject(ProgramGuide.shared)
            .environment(\.pictureLoader, loader)
            .environment(\.scenePhase, .active))
        window.isHidden = false
        return window
    }

    /// ZDF refused us after about a dozen starts in 15 minutes.
    @Test func aSecondStartShowsTheStoredPageAndAsksNoBroadcaster() async throws {
        let picture = UIGraphicsImageRenderer(size: CGSize(width: 16, height: 9)).pngData { $0.fill(CGRect(x: 0, y: 0, width: 16, height: 9)) }
        let server = CountingServer(picture: picture)
        let source = FakeCatalogSource(.zdf, rows: (1...4).map { row($0, of: .zdf, count: 20) })
        let store = HomeRowsStore(directory: folder.appending(path: "rows"))
        // New objects, like after a restart. Only the files stay.
        func start() async throws -> (window: UIWindow, loader: PictureLoader) {
            let loader = PictureLoader(
                client: HTTPClient { request in try await server.answer(try #require(request.url)) },
                files: PictureFiles(directory: folder.appending(path: "pictures"), maximumBytes: 10_000_000)
            )
            let window = try openApp(CatalogRepository(sources: [source], homeRowsStore: store), loader)
            try await wait { await store.load(.home, from: .zdf) != nil && isShown(source.rows[0], loader) }
            return (window, loader)
        }
        func close(_ window: UIWindow) {
            window.isHidden = true
            window.rootViewController = nil
        }

        let first = try await start()
        close(first.window)
        // Pictures still on their way may be asked for again
        let answered = await server.answered.filter { $0.host() == "zdf.test" }
        for url in answered { try await wait { await first.loader.stored(.image(url), pixelWidth: 100) != nil } }

        let second = try await start()
        try await server.waitUntilQuiet()
        close(second.window)

        let requests = await server.requests["zdf.test"] ?? []
        let askedAgain = requests.count { answered.contains($0) } - answered.count
        print("TIME pictures of ZDF answered in the first start \(answered.count), asked for again \(askedAgain), pages \(source.pageRequests)")
        #expect(source.pageRequests == 1)
        #expect(source.queries.isEmpty && source.seriesRequests == 0 && source.videoRequests == 0)
        #expect(!answered.isEmpty && askedAgain == 0)
    }

    @Test func homeAndAGridOnlyAskForWhatIsSeenSoon() async throws {
        let picture = UIGraphicsImageRenderer(size: CGSize(width: 16, height: 9)).pngData { $0.fill(CGRect(x: 0, y: 0, width: 16, height: 9)) }
        let server = CountingServer(picture: picture)
        let loader = PictureLoader(
            client: HTTPClient { request in try await server.answer(try #require(request.url)) },
            files: PictureFiles(directory: folder, maximumBytes: 10_000_000)
        )
        let sources = [Broadcaster.ard, .zdf, .arte].map { source in
            FakeCatalogSource(source, rows: (1...8).map { row($0, of: source, count: 20) })
        }
        let catalog = CatalogRepository(sources: sources, homeRowsStore: HomeRowsStore(directory: folder.appending(path: "rows")))
        let navigator = ProfileStore.shared.session.navigator
        let window = try openApp(catalog, loader)
        defer {
            navigator.paths = [:]
            window.isHidden = true
            window.rootViewController = nil
        }

        try await wait { sources.allSatisfy { source in source.rows.contains { isShown($0, loader) } } }
        try await server.waitUntilQuiet()
        let atStart = await server.total
        for _ in 0..<3 { try await scroll(window, by: 700, server) }
        try await wait { await server.total > atStart }
        let afterScrolling = await server.total
        let grid = row(9, of: .zdf, count: 60)
        navigator.open(.allItems(grid))
        try await wait { isShown(grid, loader) }
        for _ in 0..<2 { try await scroll(window, by: 700, server) }
        let afterGrid = await server.total
        navigator.paths = [:]
        try await server.waitUntilQuiet()
        loader.removeFromMemory()
        for _ in 0..<2 { try await scroll(window, by: -700, server) }

        let requests = await server.requests
        let twice = requests.values.reduce(0) { $0 + $1.count - Set($1).count }
        let mostAtOnce = await server.mostAtOnce.filter { $0.key.hasSuffix(".test") }
        let own = requests.filter { $0.key.hasSuffix(".test") }.mapValues(\.count)
        print("TIME picture requests: start \(atStart), scrolled three screens \(afterScrolling), grid \(afterGrid), back \(await server.total)")
        print("TIME picture requests per server \(own), at once \(mostAtOnce), twice \(twice)")
        #expect(twice == 0)
        #expect(own.count == 3)
        #expect(atStart < afterScrolling && afterScrolling < afterGrid)
        #expect(mostAtOnce.values.allSatisfy { $0 <= 4 })
    }
}

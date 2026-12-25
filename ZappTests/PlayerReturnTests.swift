import SwiftUI
import Testing
import UIKit
@testable import Zapp

/// The main view appears again whenever the player above it closes. The user stays where he was.
@MainActor
@Suite(.serialized)
struct PlayerReturnTests {
    private let store: ProfileStore
    private let catalog: CatalogRepository
    private let window: UIWindow
    private let film = CatalogItem(id: "film", source: .ard, kind: .video, title: "Film")

    init() throws {
        let device = try #require(UserDefaults(suiteName: UUID().uuidString))
        store = ProfileStore(
            device: device, downloads: DownloadStore(defaults: device), firstId: UUID().uuidString,
            oldFolder: URL.temporaryDirectory.appending(path: UUID().uuidString), kidsPin: .inMemory()
        )
        store.session.settings.hasCompletedOnboarding = true
        catalog = CatalogRepository(
            sources: [FakeCatalogSource(.ard)],
            homeRowsStore: HomeRowsStore(directory: .temporaryDirectory.appending(path: UUID().uuidString))
        )
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        window = scene.map(UIWindow.init(windowScene:)) ?? UIWindow()
    }

    private var navigator: Navigator { store.session.navigator }

    private func open() async throws {
        let client = HTTPClient { _ in throw URLError(.notConnectedToInternet) }
        let guide = ProgramGuide(
            store: ProgramStore(client: client, directory: .temporaryDirectory.appending(path: UUID().uuidString)),
            server: ZappAPI(client: client), loadZdfPicture: { nil }, asksZdf: { false }
        )
        window.rootViewController = UIHostingController(rootView: ReturnRoot(store: store, catalog: catalog)
            .environmentObject(store)
            .environmentObject(PlaybackStarter(catalog: catalog))
            .environmentObject(NetworkMonitor.shared)
            .environmentObject(guide))
        window.makeKeyAndVisible()
        try await Task.sleep(for: .milliseconds(700))
    }

    /// What the player does to the pages below it.
    private func openAndClosePlayer() async throws {
        let root = try #require(window.rootViewController)
        let player = UIViewController()
        player.modalPresentationStyle = .fullScreen
        await withCheckedContinuation { done in root.present(player, animated: false) { done.resume() } }
        try await Task.sleep(for: .milliseconds(300))
        #expect(root.viewIfLoaded?.window == nil)
        await withCheckedContinuation { done in root.dismiss(animated: false) { done.resume() } }
        try await Task.sleep(for: .milliseconds(500))
    }

    private func cleanUp() {
        window.isHidden = true
        window.rootViewController = nil
        store.profiles.forEach { ProfileStorage(profileId: $0.id).delete() }
    }

    @Test(arguments: [StartPage.home, .search, .lastOpened])
    func everyPageStaysOpen(startPage: StartPage) async throws {
        defer { cleanUp() }
        store.session.settings.startPage = startPage
        try await open()
        for destination in MainDestination.allCases {
            navigator.selection = destination
            navigator.paths = [destination: [.details(film)]]
            try await Task.sleep(for: .milliseconds(300))

            try await openAndClosePlayer()

            #expect(navigator.selection == destination)
            #expect(navigator.paths[destination] == [.details(film)])
        }
    }

    @Test func classicModeAndAnotherProfileStayToo() async throws {
        defer { cleanUp() }
        store.session.settings.classicMode = true
        try await open()
        #expect(navigator.selection == .live)
        navigator.selection = .search
        navigator.paths = [.search: [.history]]
        try await openAndClosePlayer()
        #expect(navigator.selection == .search && navigator.paths[.search] == [.history])

        let other = try #require(store.create(name: "Zwei", picture: "red"))
        store.activate(other.id)
        store.session.settings.hasCompletedOnboarding = true
        try await Task.sleep(for: .milliseconds(500))
        #expect(navigator.selection == .home)
        navigator.selection = .myList
        try await openAndClosePlayer()
        #expect(navigator.selection == .myList)
    }

    @Test func searchKeepsItsText() async throws {
        defer { cleanUp() }
        try await open()
        navigator.selection = .search
        try await Task.sleep(for: .milliseconds(700))
        func field(_ view: UIView) -> UITextField? {
            view as? UITextField ?? view.subviews.lazy.compactMap { field($0) }.first
        }
        let search = try #require(field(window))
        search.becomeFirstResponder()
        search.insertText("tatort")
        try await Task.sleep(for: .milliseconds(300))

        try await openAndClosePlayer()

        #expect(navigator.selection == .search)
        #expect(field(window)?.text == "tatort")
    }

    @Test func theIntroductionOpensAgainWhenTheSettingsClose() async throws {
        defer { cleanUp() }
        try await open()
        navigator.openSettings(.about)
        try await Task.sleep(for: .seconds(1))
        let settings = try #require(window.rootViewController?.presentedViewController)

        store.session.settings.hasCompletedOnboarding = false
        navigator.showsSettings = false

        try await Task.sleep(for: .seconds(2))
        let introduction = try #require(window.rootViewController?.presentedViewController)
        #expect(introduction !== settings)
    }

    @Test func theStartPageOfTheProfileComesFirst() async throws {
        defer { cleanUp() }
        let other = try #require(store.create(name: "Zwei", picture: "red"))
        ProfileStorage(profileId: other.id).defaults.set(StartPage.live.rawValue, forKey: "general_startPage")
        store.activate(other.id)
        store.session.settings.hasCompletedOnboarding = true
        try await open()
        #expect(navigator.selection == .live)
    }
}

private struct ReturnRoot: View {
    @ObservedObject var store: ProfileStore
    let catalog: CatalogRepository

    var body: some View { MainView(catalog: catalog).session(store.session) }
}

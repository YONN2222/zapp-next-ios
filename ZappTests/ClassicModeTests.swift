import SwiftUI
import Testing
import UIKit
@testable import Zapp

@MainActor
struct ClassicModeTests {
    @Test func withoutLiveItStartsWithTheFirstTab() {
        #expect(MainDestination.startOfClassicMode(in: [.search, .live, .myList]) == .live)
        #expect(MainDestination.startOfClassicMode(in: [.myList, .search]) == .myList)
    }

    /// Like the app, with a source that counts how often it is asked.
    @Test func theClassicModeOpensOnLiveAndAsksNoCatalog() async throws {
        let profile = Profile(id: UUID().uuidString, name: "Alt")
        defer { ProfileStorage(profileId: profile.id).delete() }
        let session = ProfileSession(profile: profile, downloads: DownloadStore(defaults: UserDefaults(suiteName: UUID().uuidString)!))
        session.settings.classicMode = true
        session.settings.startPage = .search
        let source = FakeCatalogSource(.ard)
        let catalog = CatalogRepository(
            sources: [source], homeRowsStore: HomeRowsStore(directory: .temporaryDirectory.appending(path: UUID().uuidString))
        )
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: MainView(catalog: catalog)
            .session(session)
            .environmentObject(ProfileStore.shared)
            .environmentObject(PlaybackStarter(catalog: catalog))
            .environmentObject(NetworkMonitor.shared)
            .environmentObject(ProgramGuide.shared)
            .environment(\.scenePhase, .active))
        window.isHidden = false
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }

        try await Task.sleep(for: .seconds(1))
        #expect(session.navigator.selection == .live)
        for destination in [MainDestination.search, .myList, .live] {
            session.navigator.select(destination)
            try await Task.sleep(for: .milliseconds(700))
        }
        #expect(source.pageRequests == 0 && source.queries.isEmpty && source.seriesRequests == 0)

        // Everything is back afterwards
        session.settings.classicMode = false
        #expect(session.settings.startPage == .search)
        session.navigator.select(.home)
        try await Task.sleep(for: .seconds(1))
        #expect(source.pageRequests > 0)
    }

    @Test func kidsProfilesHaveNoClassicMode() {
        let profile = Profile(id: UUID().uuidString, name: "Mini", isKids: true)
        defer { ProfileStorage(profileId: profile.id).delete() }
        ProfileStorage(profileId: profile.id).defaults.set(true, forKey: "classicMode")
        let session = ProfileSession(profile: profile, downloads: DownloadStore(defaults: UserDefaults(suiteName: UUID().uuidString)!))

        #expect(!session.settings.classicMode)
    }
}

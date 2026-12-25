import SwiftUI

@main
struct ZappApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var profiles = ProfileStore.shared
    @StateObject private var playback: PlaybackStarter
    private let catalog: CatalogRepository

    init() {
        let catalog = CatalogRepository(
            sources: Broadcaster.allCases.map(\.catalogSource),
            channelFilter: { AppSettings.shared.channelFilter },
            homeGroups: { HomeLayout.groups(AppSettings.shared.homeRows) },
            searchClassicList: { try await MediathekAPI.shared.search(request: $0).result.withOurNames.results }
        )
        self.catalog = catalog
        SeriesChecker.shared.catalog = catalog
        let playback = PlaybackStarter(catalog: catalog)
        _playback = StateObject(wrappedValue: playback)
        ProfileStore.shared.onLeave = { playback.stop() }
        ProfileStore.shared.onDelete = SyncState.shared.noteDeletedProfile
        UsageReporter.shared.record(.appStart)
        DownloadManager.shared.loadShow = playback.loadShow(_:)
        DownloadManager.shared.startUp()
    }

    var body: some Scene {
        WindowGroup {
            ProfileRoot { MainView(catalog: catalog).session(profiles.session) }
                .environmentObject(profiles)
                .environmentObject(playback)
                .environmentObject(NetworkMonitor.shared)
                .environmentObject(ProgramGuide.shared)
        }
    }
}

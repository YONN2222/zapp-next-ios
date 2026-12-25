import SwiftUI

/// All screens with the bar of the system.
struct MainView: View {
    @EnvironmentObject private var channels: ChannelRepository
    @EnvironmentObject private var networkMonitor: NetworkMonitor
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var playback: PlaybackStarter
    @EnvironmentObject private var collections: CollectionStore
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var home: CatalogPageModel
    @StateObject private var geoRestriction = GeoRestrictionCheck()
    @EnvironmentObject private var navigator: Navigator
    @State private var isLaunchOver = false
    @State private var showsOnboarding = false
    @State private var lastRefresh = Date.distantPast
    @State private var width: CGFloat = 0
    private let catalog: CatalogRepository

    init(catalog: CatalogRepository) {
        self.catalog = catalog
        _home = StateObject(wrappedValue: CatalogPageModel(page: .home, catalog: catalog))
    }

    /// Only covers the very first start, later the rows of the last visit are there at once.
    private var showsLaunchScreen: Bool { navigator.selection == .home && home.rows.isEmpty && !isLaunchOver }

    private var destinations: [MainDestination] {
        let visible = settings.bottomBar.visible(MainDestination.allCases.map(\.rawValue)).compactMap(MainDestination.init)
        return settings.classicMode ? visible.filter { $0 != .home } : visible
    }

    var body: some View {
        TabView(selection: Binding(get: { navigator.selection }, set: navigator.select)) {
            ForEach(destinations, id: \.self) { destination in
                Tab(value: destination, role: destination.role(in: destinations)) {
                    NavigationStack(path: path(of: destination)) {
                        root(of: destination)
                            .navigationDestination(for: CatalogRoute.self, destination: page)
                    }
                    .zoomNavigation()
                } label: {
                    Label(destination.name, systemImage: destination.icon)
                }
                .accessibilityIdentifier("tab-\(destination.rawValue)")
            }
        }
        // Without a new one the pages stay black when the selected tab is the one that goes away
        .id(settings.classicMode)
        .environment(\.pageMargin, Layout.pageMargin(width))
        .appearance(settings)
        .usageNumbers(mayAsk: isLaunchOver && settings.hasCompletedOnboarding && !settings.isKids, reporter: .shared)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .tabViewStyle(.sidebarAdaptable)
        .tabBarMinimizes()
        .overlay { PlaybackStatusView() }
        .overlay {
            ZStack {
                if showsLaunchScreen { LaunchAnimationView().transition(.opacity) }
            }
            .animation(.easeOut(duration: 0.15), value: showsLaunchScreen)
        }
        .task {
            try? await Task.sleep(for: .seconds(1))
            isLaunchOver = true
        }
        .sheet(isPresented: $navigator.showsSettings, onDismiss: settingsClosed) { SettingsView() }
        .fullScreenCover(isPresented: $showsOnboarding) {
            OnboardingView(isPresented: $showsOnboarding)
                .onDisappear { settings.hasCompletedOnboarding = true }
        }
        .titledSheet("geo_restriction_title", isPresented: Binding(
            get: { geoRestriction.showsWarning },
            set: { if !$0 { geoRestriction.acknowledgeWarning() } }
        )) {
            GeoRestrictionInfoView(
                regionDescription: geoRestriction.regionName,
                onDismiss: geoRestriction.acknowledgeWarning
            )
        }
        // Here and not beside the buttons, those can scroll away while it is open
        .sheet(isPresented: $collections.isChoosing) {
            if let title = collections.chosenTitle { AddToCollectionSheet(title: title) }
        }
        // Here and not in the settings, a backup can change it too
        .onChange(of: settings.downloadOverWifiOnly) { DownloadManager.shared.conditionsChanged() }
        .onReceive(networkMonitor.$connectionType) { _ in geoRestriction.check() }
        .onReceive(NotificationCenter.default.publisher(for: .openSettings)) { _ in navigator.openSettings(.player) }
        // Not `initial`, that also runs when the player closes and would close all pages
        .onChange(of: settings.classicMode) { _, isClassic in
            navigator.paths = [:]
            if isClassic && navigator.selection == .home { navigator.selection = .startOfClassicMode(in: destinations) }
        }
        .onChange(of: destinations) { _, destinations in
            if !destinations.contains(navigator.selection) { navigator.selection = destinations.first ?? .live }
        }
        .onChange(of: navigator.selection) { _, selection in
            if !settings.classicMode { settings.lastDestination = selection }
        }
        .onAppear {
            guard !navigator.hasStarted else { return }
            navigator.hasStarted = true
            showsOnboarding = !settings.hasCompletedOnboarding
            let start = settings.classicMode ? .startOfClassicMode(in: destinations)
                : settings.startPage == .lastOpened ? settings.lastDestination : MainDestination(rawValue: settings.startPage.rawValue)
            if let start, destinations.contains(start) { navigator.selection = start }
        }
        // After everything that sets the first page
        .task(id: navigator.target) { openTarget() }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active { refresh() }
        }
    }

    @ViewBuilder
    private func root(of destination: MainDestination) -> some View {
        switch destination {
        case .home:
            HomeView(model: home, catalog: catalog, onOpen: open, onNavigate: navigator.open)
        case .live:
            LiveView()
        case .search:
            if settings.classicMode {
                MediathekView(onOpen: { navigator.open(.show($0)) })
            } else {
                SearchView(catalog: catalog, onOpen: open, onNavigate: navigator.open)
            }
        case .myList:
            MyListView(onNavigate: navigator.open, onOpenSettings: { navigator.openSettings() })
        }
    }

    @ViewBuilder
    private func page(_ route: CatalogRoute) -> some View {
        switch route {
        case .category(let page):
            CategoryView(page: page, catalog: catalog, onOpen: open, onShowAll: { navigator.open(.allItems($0)) })
        case .allItems(let row):
            AllItemsView(row: row, catalog: catalog, onOpen: open)
        case .genre(let key):
            GenrePage(key: key, catalog: catalog, onOpen: open)
        case .details(let item):
            DetailsView(item: item, catalog: catalog, onOpen: open)
                .zoomDestination(item.libraryId)
        case .library(let section):
            LibrarySectionView(section: section, onNavigate: navigator.open)
        case .collection(let id):
            CollectionView(id: id, onNavigate: navigator.open)
        case .wholeMediathek:
            MediathekView(isOwnPage: true, onOpen: { navigator.open(.show($0)) })
        case .program:
            ProgramView()
        case .history:
            HistoryView()
        case .statistics:
            StatisticsView()
        case .show(let show):
            MediathekDetailView(show: show)
                .zoomDestination(show.id)
        }
    }

    /// Live streams have no page of their own.
    private func open(_ item: CatalogItem) {
        if item.kind == .live {
            playback.play(item)
        } else {
            navigator.open(.details(item))
        }
    }

    private func settingsClosed() {
        // The user wants to see it again
        showsOnboarding = !settings.hasCompletedOnboarding
        openTarget()
    }

    private func openTarget() {
        guard let target = navigator.target else { return }
        // A player above the settings would close with them, so the target waits until they are gone
        if navigator.showsSettings {
            navigator.showsSettings = false
            return
        }
        navigator.target = nil
        switch target {
        case .channel(let id):
            if let channel = channels.channels.first(where: { $0.id == id }) { playback.play(channel) }
        case .started(let id):
            if let started = MediathekRepository.shared.startedShows.first(where: { $0.apiId == id }) { playback.play(started.show) }
        case .details(let item):
            playback.stop()
            navigator.open(.details(item))
        case .myList:
            playback.stop()
            if destinations.contains(.myList) { navigator.selection = .myList }
        }
    }

    private func path(of destination: MainDestination) -> Binding<[CatalogRoute]> {
        Binding(
            get: { navigator.paths[destination] ?? [] },
            set: { navigator.paths[destination] = $0 }
        )
    }

    private func refresh() {
        guard Date().timeIntervalSince(lastRefresh) >= 30 else { return }
        lastRefresh = Date()
        geoRestriction.restart()
        Task { await channels.refresh() }
    }
}

private extension View {
    @ViewBuilder
    func tabBarMinimizes() -> some View {
        if #available(iOS 26, *) { tabBarMinimizeBehavior(.onScrollDown) } else { self }
    }
}

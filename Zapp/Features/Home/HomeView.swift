import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var ownRows: OwnRowStore
    @EnvironmentObject private var collections: CollectionStore
    @EnvironmentObject private var personalRows: PersonalRows
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var navigator: Navigator
    @EnvironmentObject private var library: MediathekRepository
    @EnvironmentObject private var savedItems: SavedItemStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.pageMargin) private var pageMargin
    @ObservedObject var model: CatalogPageModel
    @StateObject private var ownContents = OwnRowContents()
    let catalog: CatalogRepository
    let onOpen: (CatalogItem) -> Void
    let onNavigate: (CatalogRoute) -> Void
    @State private var topInset: CGFloat = 0
    @State private var width: CGFloat = 0
    @State private var cleaner = HomeCleaner()
    @State private var country: String?

    var body: some View {
        let isArranged = settings.homeRows != Arrangement()
        let arrangement = settings.isKids ? Arrangement() : HomeLayout.arrangement(settings.homeRows)
        let cleaned = cleaner.clean(
            HomeLayout.ordered(personalRows.rows + model.rows, arrangement: arrangement), isForKids: settings.isKids, country: country
        )
        let hero = settings.showsHero ? heroItems(
            from: model.rows, firstRow: cleaned.first, finishedIds: finishedIds, country: country, isOnPhone: width <= Layout.wideWidth
        ) : []
        let rows = withoutHeroInFront(cleaned, hero: hero)
        let sections = HomeLayout.sections(
            rows: rows, arrangement: arrangement, ownRows: ownRows.rows, ownItems: ownContents.items,
            collections: collections.collections, year: yearOfCard,
            maximumRows: isArranged || settings.isKids ? nil : HomeFilter.shared.rules.maximumRows, empty: emptyKeys
        )

        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                top(hero)
                ForEach(sections) { section in
                    switch section {
                    case .year(let review): YearCard(review: review)
                    case .continueWatching: LibraryRow(section: .continueWatching, title: "continue_watching", onNavigate: onNavigate)
                    case .live: LiveNowRow()
                    case .myList: LibraryRow(section: .saved, title: "nav_my_list", onNavigate: onNavigate)
                    case .catalog(let rows): CatalogRows(rows: rows, onOpen: onOpen, onShowAll: { onNavigate(.allItems($0)) })
                    case .shows(let row, let shows): ShowsRow(title: row.name, shows: shows, onNavigate: onNavigate)
                    case .collection(let collection): CollectionHomeRow(collection: collection, onNavigate: onNavigate)
                    }
                }
                if !settings.isKids {
                    if !model.rows.isEmpty { GenreChips(onOpen: { onNavigate(.genre($0)) }) }
                    customizing(isEmpty: sections.isEmpty)
                }
            }
            .padding(.bottom, Layout.pageBottomSpacing)
            // The poster reaches up behind the header, to the edge of the screen
            .padding(.top, -topInset)
        }
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { topInset = $0 }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 40 } action: { _, isScrolled in
            model.isScrolled = isScrolled
        }
        // A task of its own, because the page changes while it loads and would cancel it
        .refreshable { await Task { await load(isForced: true) }.value }
        .overlay {
            if model.rows.isEmpty { emptyState }
        }
        .background(Color.zappBackground)
        // The chips stand right below the title
        .pictureUnderBar(clearFor: 8)
        .navigationTitle("nav_home")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(removing: .title)
        .toolbar { HomeToolbar() }
        // Also loads when the app comes back
        .task(id: scenePhase) {
            if scenePhase == .active { await load(waits: true) }
        }
        .onChange(of: settings.channelFilter) { Task { await load() } }
        .onChange(of: ownRows.rows) { Task { await loadOwnRows() } }
        // A hidden row is shown again, maybe nobody was asked for it yet
        .onChange(of: settings.homeRows.hidden) { Task { await load() } }
        // The player covers the page when a show ends, so nobody sees the rows change
        .onChange(of: history.entries.first?.id) { Task { await updatePersonalRows() } }
        .onChange(of: settings.remembersHistory) { Task { await updatePersonalRows() } }
        .accessibilityIdentifier("home")
    }

    private var yearOfCard: YearInReview? {
        guard settings.remembersHistory, !settings.isKids, let year = YearInReview.cardYear() else { return nil }
        return YearInReview(year: year, entries: history.entries)
    }

    /// Rows without content do not count.
    private var emptyKeys: Set<String> {
        var keys = Set<String>()
        if library.continueWatching.isEmpty { keys.insert(HomeLayout.continueKey) }
        if savedItems.titles.isEmpty { keys.insert(HomeLayout.myListKey) }
        return keys
    }

    private var finishedIds: Set<String> { Set(library.startedShows.filter(\.isFinished).map(\.apiId)) }

    @ViewBuilder
    private func top(_ hero: [CatalogItem]) -> some View {
        if settings.showsHero {
            HeroPager(items: hero, changesByItself: settings.changesHero, onOpen: onOpen)
                .overlay(alignment: .top) { chips.padding(.top, topInset) }
        } else {
            chips.padding(.top, topInset)
        }
    }

    /// Children have one page for everything.
    @ViewBuilder
    private var chips: some View {
        if !settings.isKids { CategoryChips { onNavigate(.category($0)) } }
    }

    private func customizing(isEmpty: Bool) -> some View {
        VStack(spacing: 0) {
            if isEmpty { EmptyPage("all_hidden", systemImage: "eye.slash") }
            Button { navigator.openSettings(.home) } label: {
                Label("customize_home", systemImage: "slider.horizontal.3")
            }
            .sideButton()
            .fixedSize()
            .accessibilityIdentifier("customize-home")
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, pageMargin)
        .padding(.top, 36)
    }

    @ViewBuilder
    private var emptyState: some View {
        Color.zappBackground.ignoresSafeArea()
        if model.isLoading {
            PagePlaceholder(showsHero: settings.showsHero)
                .frame(minHeight: 0, maxHeight: .infinity, alignment: .top)
                .clipped()
                .ignoresSafeArea()
        } else {
            PageErrorView { Task { await load() } }
        }
    }

    private func load(isForced: Bool = false, waits: Bool = false) async {
        await model.load(isForced: isForced, waits: waits)
        country = await catalog.country(for: model.rows)
        await updatePersonalRows()
        await loadOwnRows(isForced: isForced)
    }

    private func updatePersonalRows() async {
        await personalRows.update(from: model.rows, catalog: catalog)
    }

    private func loadOwnRows(isForced: Bool = false) async {
        let visible = ownRows.rows.filter { $0.search != nil && !settings.homeRows.hidden.contains($0.homeKey) }
        await ownContents.load(visible, channelFilter: settings.channelFilter, isForced: isForced) { try await $0.load(catalog: catalog) }
    }
}

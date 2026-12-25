import SwiftUI

/// The parts of the search page while nothing is typed.
enum SearchSection: String, CaseIterable {
    case recent, categories, genres

    var title: String {
        switch self {
        case .recent: String(localized: "recent_searches")
        case .categories: String(localized: "categories")
        case .genres: String(localized: "genres")
        }
    }
}

/// Searches all broadcasters at once.
struct SearchView: View {
    @EnvironmentObject private var searches: SearchHistoryStore
    @EnvironmentObject private var savedItems: SavedItemStore
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var navigator: Navigator
    @Environment(\.pageMargin) private var pageMargin
    @StateObject private var model: SearchModel
    @StateObject private var genres = GenreRowsModel()
    private let catalog: CatalogRepository
    private let onOpen: (CatalogItem) -> Void
    private let onNavigate: (CatalogRoute) -> Void

    init(
        catalog: CatalogRepository,
        onOpen: @escaping (CatalogItem) -> Void,
        onNavigate: @escaping (CatalogRoute) -> Void
    ) {
        _model = StateObject(wrappedValue: SearchModel(catalog: catalog))
        self.catalog = catalog
        self.onOpen = onOpen
        self.onNavigate = onNavigate
    }

    var body: some View {
        List {
            if settings.channelFilter.showsNothing {
                AllChannelsOff()
            } else if model.trimmedQuery.isEmpty {
                emptySearch
            } else {
                results
            }
        }
        .listStyle(.plain)
        .scrollDismissesKeyboard(.immediately)
        .refreshable { await model.refresh() }
        .searchTools(
            prompt: "search_prompt", query: $model.query, limits: $model.limits.current,
            sources: settings.sources.visible(Broadcaster.allCases.map(\.rawValue)), settingsPage: .search, onSubmit: remember
        )
        .searchScopes($model.filter, activation: .onSearchPresentation) {
            ForEach(SearchFilter.allCases, id: \.self) { Text($0.title).tag($0) }
        }
        .background(Color.zappBackground)
        .navigationTitle("nav_search")
        .onChange(of: settings.searchStandard, initial: true) { _, standard in model.limits.follow(standard) }
        .onChange(of: settings.searchOrder, initial: true) { _, order in model.order = order }
        .onChange(of: settings.channelFilter, initial: true) { _, filter in model.channelFilter = filter }
        .task(id: model.request) { await model.search() }
    }

    private func remember() {
        if settings.remembersSearches {
            searches.record(model.trimmedQuery)
        }
    }

    @ViewBuilder
    private var emptySearch: some View {
        // Without stored searches that part has nothing to show
        let hasHistory = !searches.entries.isEmpty
        let sections = settings.searchSections.visible(SearchSection.allCases.map(\.rawValue))
            .compactMap(SearchSection.init)
            .filter { $0 == .recent ? hasHistory : !settings.isKids }
        ForEach(sections, id: \.self) { section in
            switch section {
            case .recent:
                RecentSearches { model.query = $0 }
            case .categories:
                categories
            case .genres:
                GenreTiles(model: genres, catalog: catalog) { onNavigate(.allItems($0)) }
            }
        }
        if !settings.isKids {
            Button { onNavigate(.wholeMediathek) } label: {
                Label("whole_mediathek_as_list", systemImage: "list.bullet")
            }
            .sideButton()
            .padding(.horizontal, pageMargin)
            .fullWidthRow()
            .accessibilityIdentifier("open-whole-mediathek")
        }
        if sections.isEmpty && !settings.isKids {
            EmptyPage("all_hidden", systemImage: "eye.slash") {
                Button("customize") { navigator.openSettings(.search) }.sideButton().fixedSize()
            }
            .fullWidthRow()
        }
    }

    private var categories: some View {
        Section {
            CardGrid(isPoster: false) {
                CategoryTile(title: Text("category_series")) { onNavigate(.category(.series)) }
                CategoryTile(title: Text("category_films")) { onNavigate(.category(.films)) }
                CategoryTile(title: Text("category_documentaries")) { onNavigate(.category(.documentaries)) }
            }
            .fullWidthRow()
        } header: {
            SearchHeading("categories")
        }
    }

    @ViewBuilder
    private var results: some View {
        let items = model.items

        ActiveFilter(limits: $model.limits.current)
        if model.isLoading {
            PageLoadingView().padding(40).fullWidthRow()
        } else if model.hasFailed {
            PageErrorView { Task { await model.search() } }.fullWidthRow()
        } else if items.isEmpty {
            ContentUnavailableView.search(text: model.searchedQuery).fullWidthRow()
        }
        if !items.isEmpty && !settings.isKids {
            SaveAsRowButton(search: model.ownRowSearch).fullWidthRow()
        }
        ForEach(items, id: \.libraryId) { item in
            Button {
                remember()
                onOpen(item)
            } label: {
                SearchResultRow(item: item)
            }
            .buttonStyle(.plain)
            .swipeActions { SaveSwipe(isSaved: savedItems.contains(item)) { savedItems.toggle(item) } }
            .pageRow(pageMargin)
            .accessibilityIdentifier("search-result")
        }
    }
}

private extension SearchFilter {
    var title: LocalizedStringKey {
        switch self {
        case .all: "filter_all"
        case .series: "category_series"
        case .films: "category_films"
        case .videos: "filter_videos"
        }
    }
}

/// Swiping over a result puts it on the list or takes it off again.
struct SaveSwipe: View {
    let isSaved: Bool
    let action: () -> Void

    var body: some View {
        Button(isSaved ? "remove_from_list" : "add_to_list", systemImage: isSaved ? "bookmark.slash" : "bookmark", action: action).tint(.gray)
    }
}

struct CategoryTile: View {
    let title: Text
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            title
                .font(.barlow(.headline))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 8)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 72)
                .background(Color.zappSurface)
                .cover()
        }
        .buttonStyle(.plain)
    }
}

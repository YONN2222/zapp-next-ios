import SwiftUI

/// Series, films or documentaries of all broadcasters.
struct CategoryView: View {
    /// More only makes the page longer, all genres are in the search.
    private static let maximumRows = 10

    @StateObject private var model: CatalogPageModel
    private let title: LocalizedStringKey
    private let onOpen: (CatalogItem) -> Void
    private let onShowAll: (CatalogRow) -> Void

    init(
        page: CatalogPage,
        catalog: CatalogRepository,
        onOpen: @escaping (CatalogItem) -> Void,
        onShowAll: @escaping (CatalogRow) -> Void
    ) {
        _model = StateObject(wrappedValue: CatalogPageModel(page: page, catalog: catalog))
        title = switch page {
        case .films: "category_films"
        case .documentaries: "category_documentaries"
        case .home, .series, .kids: "category_series"
        }
        self.onOpen = onOpen
        self.onShowAll = onShowAll
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if model.rows.isEmpty && model.isLoading { PagePlaceholder() }
                CatalogRows(rows: Array(model.rows.prefix(Self.maximumRows)), onOpen: onOpen, onShowAll: onShowAll)
            }
            .padding(.bottom, Layout.pageBottomSpacing)
        }
        .refreshable { await Task { await model.load(isForced: true) }.value }
        .overlay {
            if model.rows.isEmpty && !model.isLoading {
                PageErrorView { Task { await model.load() } }
            }
        }
        .background(Color.zappBackground)
        .navigationTitle(title)
        .task { await model.load() }
    }
}

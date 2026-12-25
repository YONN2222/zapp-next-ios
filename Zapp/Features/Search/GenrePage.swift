import SwiftUI

/// The genres as one row at the end of home. Nothing is loaded before one is opened.
struct GenreChips: View {
    @Environment(\.pageMargin) private var pageMargin
    let onOpen: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Layout.rowTitleSpacing) {
            Text("browse_by_genre").font(.barlow(.title3)).foregroundStyle(.white).accessibilityAddTraits(.isHeader)
                .padding(.horizontal, pageMargin)
            ScrollView(.horizontal, showsIndicators: false) {
                GlassGroup {
                    LazyHStack(spacing: 8) {
                        ForEach(HomeFilter.shared.rules.genres, id: \.self) { key in
                            Button(CatalogRow.groupTitle(key)) { onOpen(key) }.accessibilityIdentifier("genre-\(key)")
                        }
                    }
                }
                .chipButton()
                .padding(.horizontal, pageMargin)
            }
            .frame(height: 48)
        }
        .padding(.top, Layout.rowTopSpacing)
    }
}

/// Everything of one genre, from all pages of the catalog.
struct GenrePage: View {
    @StateObject private var model = GenreRowsModel()
    @State private var isLoading = true
    let key: String
    let catalog: CatalogRepository
    let onOpen: (CatalogItem) -> Void

    var body: some View {
        Group {
            if isLoading {
                PageLoadingView()
            } else if let row = model.rows.first(where: { $0.id == key }) {
                AllItemsView(row: row, catalog: catalog, onOpen: onOpen)
            } else {
                PageErrorView { Task { await load() } }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.zappBackground)
        .navigationTitle(CatalogRow.groupTitle(key))
        .task { if isLoading { await load() } }
    }

    private func load() async {
        isLoading = true
        await model.load(from: catalog)
        if !Task.isCancelled { isLoading = false }
    }
}

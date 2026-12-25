import Combine
import OSLog
import SwiftUI

/// Everything of one row, loaded page by page.
struct AllItemsView: View {
    @StateObject private var model: AllItemsModel
    private let onOpen: (CatalogItem) -> Void

    init(row: CatalogRow, catalog: CatalogRepository, onOpen: @escaping (CatalogItem) -> Void) {
        _model = StateObject(wrappedValue: AllItemsModel(row: row, catalog: catalog))
        self.onOpen = onOpen
    }

    var body: some View {
        // Later pages can bring items without a poster, the first ones decide
        let showsExpiry = model.row.id == CatalogRow.expiringId
        let isPoster = model.firstItems.showsPosters && !showsExpiry
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                CardGrid(isPoster: isPoster) {
                    ForEach(model.row.items, id: \.libraryId) { item in
                        Button {
                            onOpen(item)
                        } label: {
                            CatalogCard(item: item, isPoster: isPoster, showsExpiry: showsExpiry)
                        }
                        .buttonStyle(.plain)
                        .onAppear {
                            if item == model.row.items.loadingPoint { Task { await model.loadMore() } }
                        }
                    }
                }
                if model.hasFailed {
                    Button("try_again") { Task { await model.loadMore() } }
                        .sideButton()
                        .frame(maxWidth: 480)
                        .padding(24)
                } else if !model.row.nextPages.isEmpty {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(24)
                        // Usually out of view, the next page is there before
                        .id(model.row.items.count)
                        .task { await model.loadMore() }
                }
            }
            .padding(.bottom, Layout.pageBottomSpacing)
        }
        .background(Color.zappBackground)
        .navigationTitle(model.row.title)
    }
}

extension Array {
    /// The next page is loaded as soon as this element comes into view, so nobody has to wait at the end.
    var loadingPoint: Element? { suffix(6).first }
}

@MainActor
final class AllItemsModel: ObservableObject {
    @Published private(set) var row: CatalogRow
    @Published private(set) var hasFailed = false
    let firstItems: [CatalogItem]
    private let catalog: CatalogRepository
    private var isLoading = false

    init(row: CatalogRow, catalog: CatalogRepository) {
        self.row = row
        firstItems = row.items
        self.catalog = catalog
    }

    func loadMore() async {
        if isLoading { return }
        isLoading = true
        defer { isLoading = false }
        hasFailed = false
        let count = row.items.count
        do {
            // A page can consist of known items only, then the next one is needed at once
            while row.items.count == count, !row.nextPages.isEmpty {
                row = try await catalog.loadMore(of: row)
            }
        } catch {
            if Task.isCancelled { return }
            let logger = Logger(subsystem: "com.yonn2222.Zapp", category: "AllItemsModel")
            logger.error("Could not load more of \(self.row.id): \(String(describing: error))")
            hasFailed = true
        }
    }
}

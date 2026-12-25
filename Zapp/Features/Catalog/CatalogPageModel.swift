import Combine
import Foundation
import OSLog

/// Rows of home or of one category.
@MainActor
final class CatalogPageModel: ObservableObject {
    @Published private(set) var rows: [CatalogRow] = []
    @Published private(set) var isLoading = true

    /// Set by the page. While somebody is further down new rows wait, so nothing on the screen jumps.
    var isScrolled = false {
        didSet { if !isScrolled { showWaitingRows() } }
    }
    private var waitingRows: [CatalogRow]?
    private let page: CatalogPage
    private let catalog: CatalogRepository

    init(page: CatalogPage, catalog: CatalogRepository) {
        self.page = page
        self.catalog = catalog
    }

    /// Keeps the items on the screen where they are and adds the others behind them.
    private func extended(_ shown: [CatalogRow], by rows: [CatalogRow]) -> [CatalogRow] {
        rows.map { row in
            guard let old = shown.first(where: { $0.id == row.id }) else { return row }
            var row = row
            let oldIds = Set(old.items.map(\.libraryId))
            row.items = old.items + row.items.filter { item in
                !oldIds.contains(item.libraryId) && !old.items.contains { $0.isSameShow(as: item) }
            }
            return row
        }
    }

    private func showWaitingRows() {
        if let waitingRows { rows = waitingRows }
        waitingRows = nil
    }

    /// Called whenever the page appears, the repository only asks the sources for expired rows.
    /// `isForced` asks for all of them. `waits` keeps new rows back while the page is scrolled.
    func load(isForced: Bool = false, waits: Bool = false) async {
        isLoading = true
        if page == .home, rows.isEmpty {
            let savedRows = await catalog.savedHomeRows()
            // Another load may have delivered fresh rows meanwhile
            if rows.isEmpty { rows = savedRows }
        }
        do {
            // Only a page that was empty fills up step by step, everything else changes at once at the end
            let wasEmpty = rows.isEmpty
            let loaded = try await catalog.loadPage(page, isForced: isForced) { part in
                if wasEmpty { rows = extended(rows, by: part) }
            }
            waitingRows = wasEmpty ? extended(rows, by: loaded) : loaded
            if !waits || wasEmpty || !isScrolled { showWaitingRows() }
        } catch is CancellationError {
            // The page went away and loads again when it is back
            return
        } catch {
            let logger = Logger(subsystem: "com.yonn2222.Zapp", category: "CatalogPageModel")
            logger.error("Could not load \(self.page.rawValue): \(String(describing: error))")
        }
        isLoading = false
    }
}

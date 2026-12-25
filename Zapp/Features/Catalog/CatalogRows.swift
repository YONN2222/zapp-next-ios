import SwiftUI

/// The rows of a page. Loads the covers of the next rows before they come into view.
struct CatalogRows: View {
    private static let rowsAhead = 2

    let rows: [CatalogRow]
    let onOpen: (CatalogItem) -> Void
    let onShowAll: (CatalogRow) -> Void

    var body: some View {
        ForEach(rows) { row in
            CatalogRowView(row: row, nextRows: nextRows(after: row), onOpen: onOpen, onShowAll: onShowAll)
        }
    }

    private func nextRows(after row: CatalogRow) -> [CatalogRow] {
        guard let index = rows.firstIndex(where: { $0.id == row.id }) else { return [] }
        return Array(rows[(index + 1)...].prefix(Self.rowsAhead))
    }
}

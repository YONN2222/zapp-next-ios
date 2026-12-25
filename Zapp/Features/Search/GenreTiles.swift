import Combine
import SwiftUI

/// The genre rows of all catalog pages, one for every group that has something to show.
@MainActor
final class GenreRowsModel: ObservableObject {
    @Published private(set) var rows: [CatalogRow] = []

    /// The pages are cached by the catalog, so coming back does not ask again. A failing page is left out.
    func load(from catalog: CatalogRepository) async {
        var pages: [[CatalogRow]] = []
        for page in [CatalogPage.home, .series, .films, .documentaries] {
            guard let rows = try? await catalog.loadPage(page) else { continue }
            pages.append(rows)
            self.rows = Self.genreRows(pages, groups: .shared)
        }
    }

    /// The rows of one group on several pages become one, without showing anything twice.
    static func genreRows(_ pages: [[CatalogRow]], groups: RowGroups) -> [CatalogRow] {
        groups.groups.compactMap { group in
            let found = pages.flatMap { $0 }.filter { $0.id == group.key }
            guard var row = found.first else { return nil }
            row.items = ItemCollection(found.flatMap(\.items)).items
            var known = Set<CatalogRowPage>()
            row.nextPages = found.flatMap(\.nextPages).filter { known.insert($0).inserted }
            return row
        }
    }
}

/// A tile for every genre, it opens the whole row.
struct GenreTiles: View {
    @ObservedObject var model: GenreRowsModel
    let catalog: CatalogRepository
    let onOpen: (CatalogRow) -> Void

    var body: some View {
        Section {
            CardGrid(isPoster: false) {
                ForEach(model.rows) { row in
                    CategoryTile(title: Text(row.title)) { onOpen(row) }
                }
            }
            .task { await model.load(from: catalog) }
            .fullWidthRow()
        } header: {
            if !model.rows.isEmpty { SearchHeading("genres") }
        }
    }
}

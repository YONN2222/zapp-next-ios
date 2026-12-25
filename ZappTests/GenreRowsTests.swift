import Testing
@testable import Zapp

@MainActor
struct GenreRowsTests {
    private func row(_ id: String, _ itemIds: [String], page: String? = nil) -> CatalogRow {
        let items = itemIds.map { CatalogItem(id: $0, source: .ard, kind: .video, title: $0) }
        let pages = page.map { [CatalogRowPage(source: .ard, address: $0)] } ?? []
        return CatalogRow(id: id, title: id, items: items, nextPages: pages)
    }

    @Test func rowsOfOneGenreOnSeveralPagesBecomeOne() {
        let pages = [
            [row("crime", ["a", "b"], page: "next"), row("current_topics:x", ["c"])],
            [row("comedy", ["d"]), row("crime", ["b", "e"], page: "next")]
        ]

        let rows = GenreRowsModel.genreRows(pages, groups: .shared)

        #expect(rows.map(\.id) == ["crime", "comedy"])
        #expect(rows.first?.items.map(\.id) == ["a", "b", "e"])
        #expect(rows.first?.nextPages.count == 1)
    }
}

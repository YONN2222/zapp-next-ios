import Foundation

nonisolated struct CatalogRow: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let title: String
    var items: [CatalogItem]
    /// Titles the broadcaster wants to show largest. They feed the large images instead of a row.
    var isStage = false
    /// More items of this row, for its own page. A joined row has one entry per source row.
    var nextPages: [CatalogRowPage] = []
}

nonisolated extension CatalogRow {
    /// The first page of a row that can have more.
    init(id: String, title: String, isStage: Bool = false, page: CatalogItemPage, source: Broadcaster) {
        self.init(
            id: id, title: title, items: page.items, isStage: isStage,
            nextPages: page.nextPage.map { [CatalogRowPage(source: source, address: $0)] } ?? []
        )
    }

    /// For lists without pages, which can have hundreds of items. No row without items.
    static func short(id: String, title: String, items: [CatalogItem]) -> [CatalogRow] {
        items.isEmpty ? [] : [CatalogRow(id: id, title: title, items: Array(items.prefix(24)))]
    }
}

/// A page that is not loaded yet. `address` is only understood by the source that made it.
nonisolated struct CatalogRowPage: Codable, Hashable, Sendable {
    let source: Broadcaster
    let address: String
}

/// Some items of a row.
nonisolated struct CatalogItemPage: Sendable {
    var items: [CatalogItem]
    var nextPage: String?
}

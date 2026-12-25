/// Remembers the cleaned rows, because the view asks for them again with every change on the page.
final class HomeCleaner {
    private struct Wanted: Equatable {
        let rows: [CatalogRow]
        let isForKids: Bool
        let country: String?
    }

    private var last: (wanted: Wanted, rows: [CatalogRow])?

    /// The page for children has other rows and short shows, there only repetitions go.
    func clean(_ rows: [CatalogRow], isForKids: Bool, country: String?) -> [CatalogRow] {
        let wanted = Wanted(rows: rows, isForKids: isForKids, country: country)
        if let last, last.wanted == wanted { return last.rows }
        let cleaned = isForKids
            ? RowJoiner(groups: .shared).withoutRepetitions(rows)
            : HomeFilter.shared.clean(rows, country: country).rows
        last = (wanted, cleaned)
        return cleaned
    }
}

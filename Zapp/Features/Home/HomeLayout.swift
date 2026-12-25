import Foundation

/// Which rows home shows in which order. The settings of home list the same keys.
enum HomeLayout {
    enum Section: Identifiable {
        /// The card of "Dein Zapp-Jahr", only in December and January.
        case year(YearInReview)
        case continueWatching
        case live
        case myList
        /// Rows that follow each other stay together, so each one can load the pictures of the next.
        case catalog([CatalogRow])
        /// An own row with results of the classic search.
        case shows(OwnRow, [MediathekShow])
        /// An own row with the shows of a collection.
        case collection(ShowCollection)

        var id: String {
            switch self {
            case .year: yearKey
            case .continueWatching: continueKey
            case .live: liveKey
            case .myList: myListKey
            case .catalog(let rows): "catalog-" + (rows.first?.id ?? "")
            case .shows(let row, _): row.homeKey
            case .collection(let collection): "collection-" + collection.id.uuidString
            }
        }
    }

    private static let yearKey = "year_in_review"
    static let continueKey = "continue_watching"
    private static let liveKey = "live"
    static let myListKey = "my_list"
    private static let topicsKey = RowGroups.topicsKey

    /// Everything that can be moved and hidden, in the default order.
    static func keys(ownRows: [OwnRow]) -> [String] {
        [yearKey, continueKey, liveKey, PersonalRows.forYouId, myListKey] + HomeFilter.shared.rules.rows
            + [PersonalRows.becauseId, CatalogRow.expiringId] + ownRows.map(\.homeKey) + moreKeys
    }

    /// Off until somebody wants them, so home stays short.
    static let moreKeys = [topicsKey] + RowGroups.shared.groups.map(\.key).filter { !HomeFilter.shared.rules.rows.contains($0) }

    /// Whoever has arranged home keeps it as it is.
    static func arrangement(_ stored: Arrangement) -> Arrangement {
        stored == Arrangement() ? Arrangement(hidden: Set(moreKeys)) : stored
    }

    /// The rows of the broadcasters that home needs. Nobody has to be asked for the others.
    static func groups(_ arrangement: Arrangement) -> Set<String> {
        Set((HomeFilter.shared.rules.rows + moreKeys).filter { !self.arrangement(arrangement).hidden.contains($0) })
    }

    static func title(of key: String, ownRows: [OwnRow]) -> String {
        switch key {
        case yearKey: String(localized: "year_title")
        case continueKey: String(localized: "continue_watching")
        case liveKey: String(localized: "live_now")
        case myListKey: String(localized: "nav_my_list")
        case topicsKey: String(localized: "current_topics")
        default: ownRows.first { $0.homeKey == key }?.name ?? CatalogRow.groupTitle(key)
        }
    }

    /// The rows of the catalog in the order of home. A show stays in the first row it appears in.
    static func ordered(_ rows: [CatalogRow], arrangement: Arrangement) -> [CatalogRow] {
        arrangement.visible(keys(ownRows: [])).flatMap { key in rows.filter { !$0.isStage && self.key(of: $0) == key } }
    }

    /// `rows` are already cleaned. `empty` are the keys of the library that have nothing to show.
    static func sections(
        rows: [CatalogRow], arrangement: Arrangement, ownRows: [OwnRow], ownItems: [OwnRow.ID: OwnRowItems],
        collections: [ShowCollection] = [], year: YearInReview? = nil, maximumRows: Int? = nil, empty: Set<String> = []
    ) -> [Section] {
        let keys = arrangement.visible(keys(ownRows: ownRows)).filter { !empty.contains($0) }
        let unique = Dictionary(grouping: rows) { self.key(of: $0) }

        var sections: [Section] = []
        for key in keys {
            switch key {
            case yearKey:
                if let year { sections.append(.year(year)) }
            case continueKey: sections.append(.continueWatching)
            case liveKey: sections.append(.live)
            case myListKey: sections.append(.myList)
            default:
                guard let ownRow = ownRows.first(where: { $0.homeKey == key }) else {
                    let room = maximumRows.map { max(0, $0 - count(sections)) } ?? .max
                    append(Array((unique[key] ?? []).prefix(room)), to: &sections)
                    continue
                }
                if let collectionId = ownRow.collectionId {
                    if let collection = collections.first(where: { $0.id == collectionId }), !collection.shows.isEmpty {
                        sections.append(.collection(collection))
                    }
                    continue
                }
                // The user asked for exactly these shows, so they may repeat others
                switch ownItems[ownRow.id] {
                case .catalog(let items) where !items.isEmpty:
                    append([CatalogRow(id: key, title: ownRow.name, items: items)], to: &sections)
                case .mediathek(let shows) where !shows.isEmpty:
                    sections.append(.shows(ownRow, shows))
                default: break
                }
            }
        }
        return sections
    }

    private static func count(_ sections: [Section]) -> Int {
        sections.reduce(0) { sum, section in
            if case .catalog(let rows) = section { sum + rows.count } else { sum + 1 }
        }
    }

    private static func key(of row: CatalogRow) -> String {
        row.isTopic ? topicsKey : row.id
    }

    private static func append(_ rows: [CatalogRow], to sections: inout [Section]) {
        if rows.isEmpty { return }
        if case .catalog(let previous) = sections.last {
            sections[sections.count - 1] = .catalog(previous + rows)
        } else {
            sections.append(.catalog(rows))
        }
    }
}

extension OwnRow {
    /// Its key in the order of home.
    var homeKey: String { "own_" + id.uuidString }
}

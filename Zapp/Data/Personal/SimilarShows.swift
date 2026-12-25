/// "Mehr davon" on a details page, and "Weil du ... geschaut hast" on home.
nonisolated enum SimilarShows {
    static let minimumOnDetails = 3
    static let minimumOnHome = 5
    private static let maximumItems = 24

    /// First what the source recommends, then shows of the same genre group. Empty if there are too few.
    /// `rows` are joined rows, so their ids are the keys of the groups.
    static func choose(
        recommended: [CatalogItem], genre: String?, rows: [CatalogRow], leavingOut: ShowKeys, minimum: Int,
        country: String? = nil
    ) -> [CatalogItem] {
        let sameGenre = rows.filter { $0.id == genre && RowGroups.isGenre($0.id) }.flatMap(\.items)
        var known = leavingOut
        let chosen = (recommended + sameGenre).filter { item in
            item.kind != .live && item.countryLimit?.blocks(country) != true && known.insert(item)
        }
        return chosen.count >= minimum ? Array(chosen.prefix(maximumItems)) : []
    }

    /// The series or film that was finished last, the reason for the row on home.
    static func lastFinished(_ shows: [UserShow]) -> UserShow? {
        shows.filter { $0.isFinished && $0.kind != .live }.max { $0.date < $1.date }
    }
}

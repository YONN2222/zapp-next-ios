import Foundation

/// Says which rows of the broadcasters show the same kind of content.
nonisolated struct RowGroups: Decodable, Sendable {
    nonisolated struct Group: Decodable, Sendable {
        let key: String
        let titles: Set<String>
        let zdfTabs: Set<String>
    }

    /// Stands for all rows without a group.
    static let topicsKey = "current_topics"

    let groups: [Group]
    let skipped: Set<String>

    /// The table that both apps share.
    static let shared: RowGroups = {
        guard let url = Bundle.main.url(forResource: "row-groups", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let groups = try? JSONDecoder().decode(RowGroups.self, from: data) else {
            fatalError("row-groups.json is missing or broken")
        }
        return groups
    }()

    private static let maximumRows = 14
    private static let maximumUnknownRows = 4

    /// The part of a title that counts, "Comedy" for "Comedy | Lustige Serien".
    static func shownTitle(_ title: String) -> String {
        let end = title.firstRange(of: " | ")?.lowerBound ?? title.endIndex
        return title[..<end].trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Nil for rows that belong to no group. Only complete titles count: "Westend Girl | Thriller-Drama-Serie"
    /// is about one show and no thriller row.
    func group(ofTitle title: String, id: String) -> String? {
        let matched = Self.shownTitle(title).lowercased()
        return groups.first { $0.titles.contains(matched) || $0.zdfTabs.contains(id) }?.key
    }

    /// The rows of a page that are worth loading: known ones first, then a few others.
    /// Pages for children have names of their own for almost every row, so all of them count.
    func choose<Row>(from rows: [Row], page: CatalogPage = .home, title: (Row) -> String, id: (Row) -> String) -> [Row] {
        let usable = rows.filter { !isSkipped(title($0)) }
        if page == .kids { return Array(usable.prefix(Self.maximumRows)) }
        let known = usable.filter { group(ofTitle: title($0), id: id($0)) != nil }
        let unknown = usable.filter { group(ofTitle: title($0), id: id($0)) == nil }.prefix(Self.maximumUnknownRows)
        return Array((known.prefix(Self.maximumRows - unknown.count) + unknown))
    }

    private func isSkipped(_ title: String) -> Bool {
        let addition = title.components(separatedBy: " | ").dropFirst().last?.trimmingCharacters(in: .whitespaces)
        return addition == "Trailer" || skipped.contains(Self.shownTitle(title).lowercased())
    }
}

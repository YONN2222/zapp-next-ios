import Foundation

/// What home never shows: promotion, previews, clips, news of a certain day and the same show twice.
/// The rules are a table that both apps share.
nonisolated struct HomeFilter: Sendable {
    nonisolated struct Rules: Decodable, Sendable {
        nonisolated struct Kind: Decodable, Sendable {
            let kind: CatalogItemKind?
            let minimumMinutes: Int?
        }

        let words, promotion: [String]
        let editionPattern: String
        let minimumMinutes, minimumTitles, maximumTitles, maximumRows: Int
        /// What a row may contain, by its key.
        let kinds: [String: Kind]
        /// Their names promise a choice from everybody.
        let needsTwoBroadcasters, neverAlone: Set<String>
        /// Their pictures are the weakest, so others open a row they share.
        let neverFirst: Set<Broadcaster>
        /// Rows where series and films stand before single documentaries.
        let filmsFirst: Set<String>
        /// The groups that home shows by default, in their order, and those it offers as genres.
        let rows, genres: [String]
    }

    nonisolated enum Reason: String, Decodable, Sendable {
        case live, preview, edition, promotion, kind, short, blocked, repeated
    }

    nonisolated struct Removed: Equatable, Sendable {
        let row, title: String
        let reason: Reason
    }

    /// Topics belong to no group. Broadcasters have many of them, more would fill home.
    private static let maximumTopics = 2
    static let shared = HomeFilter()

    let rules: Rules

    private init() {
        guard let url = Bundle.main.url(forResource: "home-filter", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let rules = try? JSONDecoder().decode(Rules.self, from: data) else {
            fatalError("home-filter.json is missing or broken")
        }
        self.rules = rules
    }

    /// The rows in the order of home. A show stays in the first one, but a row that is not shown takes nothing away.
    func clean(_ rows: [CatalogRow], country: String? = nil) -> (rows: [CatalogRow], removed: [Removed]) {
        var shown = ShownShows()
        var cleaned: [CatalogRow] = []
        var removed: [Removed] = []
        for row in rows {
            // What the user saved or started may appear in other rows too, and one show is enough
            if row.id == CatalogRow.expiringId {
                cleaned.append(row)
                continue
            }
            // Before its shows count, so a topic that is left out takes none away
            if row.isTopic, cleaned.count(where: \.isTopic) == Self.maximumTopics { continue }
            var shows = shown
            var kept: [CatalogItem] = []
            for item in row.items {
                if let reason = reason(against: item, in: row.id, country: country) ?? (shows.add(item) ? nil : .repeated) {
                    removed.append(Removed(row: row.id, title: item.title, reason: reason))
                } else {
                    kept.append(item)
                }
            }
            guard let row = finished(row, with: kept) else { continue }
            shown = shows
            cleaned.append(row)
        }
        return (cleaned, removed)
    }

    /// Why an item is junk or does not fit to a row, nil if it is welcome.
    func reason(against item: CatalogItem, in row: String? = nil, country: String? = nil) -> Reason? {
        let title = item.title.lowercased()
        let kind = row.flatMap { rules.kinds[$0] }
        if item.kind == .live { return .live }
        if rules.words.contains(where: { title.containsWord($0) }) { return .preview }
        if title.contains(" vom "), title.range(of: rules.editionPattern, options: .regularExpression) != nil { return .edition }
        if rules.promotion.contains(where: title.contains) { return .promotion }
        if let wanted = kind?.kind, item.kind != wanted { return .kind }
        let minimumSeconds = 60 * (kind?.minimumMinutes ?? rules.minimumMinutes)
        if item.kind == .video, let seconds = item.durationSeconds, seconds < minimumSeconds { return .short }
        if item.countryLimit?.blocks(country) == true { return .blocked }
        return nil
    }

    /// Nil if too little is left of the row.
    private func finished(_ row: CatalogRow, with items: [CatalogItem]) -> CatalogRow? {
        guard items.count >= rules.minimumTitles else { return nil }
        var bySource: [[CatalogItem]] = []
        for item in items {
            if let index = bySource.firstIndex(where: { $0[0].source == item.source }) {
                bySource[index].append(item)
            } else {
                bySource.append([item])
            }
        }
        // Rows made for the profile are already in the best order
        guard RowGroups.shared.groups.contains(where: { $0.key == row.id }) else {
            return CatalogRow(id: row.id, title: row.title, items: items, nextPages: row.nextPages)
        }
        var title = row.title
        if bySource.count == 1, rules.needsTwoBroadcasters.contains(row.id) {
            if rules.neverAlone.contains(row.id) { return nil }
            title = String(localized: "row_of_broadcaster \(row.title) \(items[0].source.name)")
        }
        let weak = rules.neverFirst
        let sources = bySource.filter { !weak.contains($0[0].source) } + bySource.filter { weak.contains($0[0].source) }
        var mixed = interleave(sources)
        if rules.filmsFirst.contains(row.id) {
            let opens = { (item: CatalogItem) in !weak.contains(item.source) && isFilmOrSeries(item) }
            mixed = mixed.filter(opens) + mixed.filter { !opens($0) }
        }
        return CatalogRow(id: row.id, title: title, items: mixed, nextPages: row.nextPages)
    }

    /// Broadcasters do not say what is a film, but hardly any documentary is that long.
    private func isFilmOrSeries(_ item: CatalogItem) -> Bool {
        let minimumMinutes = rules.kinds["top_films"]?.minimumMinutes ?? 0
        return item.kind == .series || (item.durationSeconds ?? 0) >= 60 * minimumMinutes
    }
}

/// The shows of the rows so far.
private nonisolated struct ShownShows {
    private var items = ItemCollection()
    private var kinds: [String: CatalogItemKind] = [:]

    /// Returns false if the show is already there, also as another episode or as its series.
    mutating func add(_ item: CatalogItem) -> Bool {
        let name = name(item.title, item.source)
        let isEpisodeOfShown = item.kind == .video && item.subtitle.map { kinds[self.name($0, item.source)] == .series } == true
        guard kinds[name] == nil, !isEpisodeOfShown, items.add(item) else { return false }
        kinds[name] = item.kind
        return true
    }

    private func name(_ title: String, _ source: Broadcaster) -> String {
        source.rawValue + ":" + showName(title)
    }
}

/// "inside high society" for "Inside High Society (Staffel 1, Folge 2)" and "Inside High Society – Die Reichen".
nonisolated func showName(_ title: String) -> String {
    let whole = title.lowercased()
    var name = whole
    if name.contains("(") { name.replace(#/\s*\((staffel|folge|teil)?\s*\d[^)]*\)/#, with: "") }
    if name.contains("|") { name.replace(#/\s*\|\s*teil \d+.*$/#, with: "") }
    let end = [" · ", " ‧ ", " – ", " | ", " - "].compactMap { name.range(of: $0)?.lowerBound }.min()
    let words = name[..<(end ?? name.endIndex)].split { !$0.isLetter && !$0.isNumber }
    return (words.isEmpty ? whole.split { !$0.isLetter && !$0.isNumber } : words).joined(separator: " ")
}

private nonisolated extension String {
    /// "teaser" is not in "Brainteaser".
    func containsWord(_ word: String) -> Bool {
        ranges(of: word).contains { range in
            let before = range.lowerBound > startIndex ? self[index(before: range.lowerBound)] : " "
            let after = range.upperBound < endIndex ? self[range.upperBound] : " "
            return ![before, after].contains { $0.isLetter || $0.isNumber }
        }
    }
}

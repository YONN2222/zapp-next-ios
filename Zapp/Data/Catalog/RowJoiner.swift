import Foundation

/// Makes one row out of all rows with the same kind of content, without showing anything twice.
nonisolated struct RowJoiner: Sendable {
    static let minimumItems = 3
    /// Rows without a group come after this one.
    static let groupBeforeOthers = "top_docs"

    let groups: RowGroups

    /// The rows of all sources in our order. `rowsPerSource` decides whose items come first.
    func join(_ rowsPerSource: [[CatalogRow]]) -> [CatalogRow] {
        var rowsByKey: [String: [CatalogRow]] = [:]
        var otherKeys: [String] = []
        for row in interleave(rowsPerSource) where !row.isStage {
            let group = groups.group(ofTitle: row.title, id: row.id)
            let key = group ?? RowGroups.shownTitle(row.title).lowercased()
            if group == nil && rowsByKey[key] == nil { otherKeys.append(key) }
            rowsByKey[key, default: []].append(row)
        }

        let joinedOthers = otherKeys.compactMap { key in
            rowsByKey[key].map { joined($0, id: CatalogRow.topicPrefix + key, title: RowGroups.shownTitle($0[0].title)) }
        }
        var rows: [CatalogRow] = []
        for group in groups.groups {
            if let sources = rowsByKey[group.key] {
                rows.append(joined(sources, id: group.key, title: CatalogRow.groupTitle(group.key)))
            }
            if group.key == Self.groupBeforeOthers { rows += joinedOthers }
        }
        return stages(rowsPerSource) + rows.filter { $0.items.count >= Self.minimumItems }
    }

    /// More items at the end, without those that are already there.
    func appending(_ pages: [CatalogItemPage], to items: [CatalogItem]) -> [CatalogItem] {
        ItemCollection(items + interleave(pages.map(\.items))).items
    }

    /// For the home page: a show stays in the first row it appears in.
    func withoutRepetitions(_ rows: [CatalogRow]) -> [CatalogRow] {
        var shown = ItemCollection()
        return rows.compactMap { row in
            // What the user saved or started may appear in other rows too, and one show is enough
            if row.isStage || row.id == CatalogRow.expiringId { return row }
            var row = row
            row.items = row.items.filter { shown.add($0) }
            return row.items.count >= Self.minimumItems ? row : nil
        }
    }

    private func stages(_ rowsPerSource: [[CatalogRow]]) -> [CatalogRow] {
        rowsPerSource.flatMap { $0 }.filter { $0.isStage && !$0.items.isEmpty }
    }

    private func joined(_ rows: [CatalogRow], id: String, title: String) -> CatalogRow {
        CatalogRow(
            id: id,
            title: title,
            items: ItemCollection(interleave(rows.map(\.items))).items,
            nextPages: rows.flatMap(\.nextPages)
        )
    }
}

/// First element of every list, then the second of every list, and so on.
nonisolated func interleave<Element>(_ lists: [[Element]]) -> [Element] {
    let longest = lists.map(\.count).max() ?? 0
    return (0..<longest).flatMap { index in
        lists.compactMap { $0.indices.contains(index) ? $0[index] : nil }
    }
}

/// Collects items in their order and finds out when two of them are the same show.
nonisolated struct ItemCollection {
    private(set) var items: [CatalogItem] = []
    private var ids = Set<String>()
    private var positionsByTitle: [String: [Int]] = [:]

    init(_ items: [CatalogItem] = []) {
        for item in items { add(item) }
    }

    /// Returns false if the show is already there. The broadcaster that made it knows more about it
    /// and replaces the copy of another one, at the same place.
    @discardableResult
    mutating func add(_ item: CatalogItem) -> Bool {
        guard ids.insert(item.libraryId).inserted else { return false }
        let title = item.comparedTitle
        guard let position = positionsByTitle[title, default: []].first(where: { items[$0].isSameShow(as: item) }) else {
            positionsByTitle[title, default: []].append(items.count)
            items.append(item)
            return true
        }
        if items[position].isCopy && !item.isCopy { items[position] = item }
        return false
    }
}

nonisolated extension CatalogItem {
    var comparedTitle: String { Zapp.comparedTitle(title) }

    /// Broadcasters also show content of each other. Films can share a title, so their length has to fit as well.
    func isSameShow(as other: CatalogItem) -> Bool {
        if libraryId == other.libraryId { return true }
        guard kind == other.kind, comparedTitle == other.comparedTitle else { return false }
        switch kind {
        // Some broadcasters even list the same series with two ids
        case .series:
            return true
        case .video:
            // One broadcaster uses the same title for many videos, for example for all editions of its news
            guard source != other.source, let durationSeconds, let otherSeconds = other.durationSeconds else { return false }
            return abs(durationSeconds - otherSeconds) <= 60
        case .live:
            return false
        }
    }

    /// Whether the channel belongs to another broadcaster than the one that delivers it, like ZDFneo in the ARD Mediathek.
    var isCopy: Bool {
        let channel = (channel ?? "").lowercased()
        return Broadcaster.allCases.contains { $0 != source && channel.hasPrefix($0.rawValue) }
    }
}

nonisolated extension CatalogRow {
    static let topicPrefix = "current_topics:"
    /// Saved and started videos that are removed soon.
    static let expiringId = "expiring"

    static func groupTitle(_ key: String) -> String {
        String(localized: String.LocalizationValue("row_" + key))
    }

    /// Rows whose titles change all the time and that have no group.
    var isTopic: Bool { id.hasPrefix(Self.topicPrefix) }
}

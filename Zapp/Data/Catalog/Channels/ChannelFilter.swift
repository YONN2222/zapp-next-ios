/// What stays when the user has switched off Mediatheken or single channels, and in a kids profile.
/// The keys come from `ChannelTable`.
/// Not for things the user chose himself: his list, started shows, downloads and history stay.
nonisolated struct ChannelFilter: Codable, Equatable, Sendable {
    var mediathekenOff: Set<String> = []
    var channelsOff: Set<String> = []
    var isForKids = false

    /// A Mediathek that is off is not asked at all.
    func asks(_ broadcaster: Broadcaster) -> Bool {
        !mediathekenOff.contains(broadcaster.rawValue)
    }

    func shows(_ item: CatalogItem) -> Bool {
        asks(item.source) && shows(channelNamed: item.channel ?? "") && (!isForKids || KidsRule.allows(item))
    }

    /// Also for results of the classic search. Unknown names stay visible.
    func shows(channelNamed name: String) -> Bool {
        shows(ChannelTable.shared.find(name: name))
    }

    func shows(liveId: String) -> Bool {
        shows(ChannelTable.shared.find(liveId: liveId)) && (!isForKids || KidsRule.allows(liveId: liveId))
    }

    func visible(_ rows: [CatalogRow]) -> [CatalogRow] {
        if self == ChannelFilter() { return rows }
        return rows.map { row in
            var row = row
            row.items = visible(row.items, in: row)
            row.nextPages = row.nextPages.filter { asks($0.source) }
            return row
        }
    }

    /// Items of a row, also of its next pages.
    func visible(_ items: [CatalogItem], in row: CatalogRow) -> [CatalogItem] {
        (isForKids ? KidsRule.marked(items, in: row) : items).filter { shows($0) }
    }

    /// One Mediathek has to stay on. Those that only have live channels do not count.
    func canSwitchOff(_ mediathek: String, available: [Broadcaster]) -> Bool {
        Broadcaster(rawValue: mediathek) == nil || available.contains { $0.rawValue != mediathek && asks($0) }
    }

    private func shows(_ entry: (mediathek: String, channel: String)?) -> Bool {
        guard let entry else { return true }
        return !mediathekenOff.contains(entry.mediathek) && !channelsOff.contains(entry.channel)
    }
}

extension AppSettings {
    var channelFilter: ChannelFilter {
        ChannelFilter(mediathekenOff: sources.hidden, channelsOff: channelsOff.keys, isForKids: isKids)
    }
}

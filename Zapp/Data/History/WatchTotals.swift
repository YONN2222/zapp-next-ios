import Foundation

/// How long something was watched: a series, a video, a broadcaster or a genre.
nonisolated struct WatchTotal: Equatable, Sendable {
    let title: String
    let seconds: Int
    let imageUrl: String?
}

nonisolated extension Collection<HistoryEntry> {
    /// Whole seconds, so that rounding errors never decide about the order.
    var playedSeconds: Int { Int(reduce(0.0) { $0 + $1.playedSeconds }) }

    /// Most watched first, equal ones by name. Entries without a name are left out.
    func totals(by key: (HistoryEntry) -> String?, title: (HistoryEntry) -> String) -> [WatchTotal] {
        let groups = Dictionary(grouping: filter { key($0)?.isEmpty == false }, by: { key($0) ?? "" })
        return groups.values
            .map { entries in
                let newestFirst = entries.sorted { $0.start > $1.start }
                return WatchTotal(
                    title: title(newestFirst[0]),
                    seconds: entries.playedSeconds,
                    imageUrl: newestFirst.lazy.compactMap(\.imageUrl).first
                )
            }
            .sorted { ($1.seconds, $0.title.lowercased()) < ($0.seconds, $1.title.lowercased()) }
    }

    /// All episodes of a series are one show, also those of another broadcaster.
    var shows: [WatchTotal] {
        totals(by: { $0.seriesKey ?? $0.showId }, title: { $0.seriesTitle ?? $0.title })
    }

    var series: [WatchTotal] { filter { $0.seriesKey != nil }.shows }

    var channels: [WatchTotal] { totals(by: \.channelName, title: \.channelName) }

    /// The titles are keys of "row-groups.json".
    var genres: [WatchTotal] { totals(by: \.genre, title: { $0.genre ?? "" }) }
}

nonisolated extension HistoryEntry {
    /// The sources call the same channel "ARTE.DE" or "arte".
    var channelName: String { ChannelTable.shared.name(ofChannelNamed: channel) }

    var seriesKey: String? {
        seriesTitle?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? seriesId
    }
}

import Combine
import Foundation

/// The shows of the own rows. They are searched after the other rows are there, and count for 30 minutes,
/// also over a restart of the app.
@MainActor
final class OwnRowContents: ObservableObject {
    private struct Loaded: Codable {
        let search: OwnRow.Search?
        let channelFilter: ChannelFilter
        let date: Date
        let items: OwnRowItems
    }

    private static let lifetime: TimeInterval = 30 * 60

    @Published private(set) var items: [OwnRow.ID: OwnRowItems] = [:]
    private var loaded: [OwnRow.ID: Loaded]
    private let file: URL
    /// Of the last call.
    private var wantedFilter: ChannelFilter?

    /// Every profile has its own file, so its searches go with it.
    static func file(ofProfile id: String) -> URL {
        HomeRowsStore.standard.directory.appending(path: "own-rows-\(id).json")
    }

    /// Without a file it takes the one of the active profile.
    init(file: URL? = nil) {
        let file = file ?? Self.file(ofProfile: ProfileStore.shared.session.profileId)
        self.file = file
        loaded = (try? JSONDecoder().decode([OwnRow.ID: Loaded].self, from: Data(contentsOf: file))) ?? [:]
    }

    /// `rows` are all that are shown, the shows of others are forgotten. `search` asks the sources. If that fails the last shows stay.
    func load(
        _ rows: [OwnRow], channelFilter: ChannelFilter, isForced: Bool = false, now: Date = Date(),
        search: (OwnRow) async throws -> OwnRowItems
    ) async {
        wantedFilter = channelFilter
        let deleted = loaded.keys.filter { id in !rows.contains { $0.id == id } }
        if !deleted.isEmpty {
            deleted.forEach { loaded[$0] = nil }
            save()
        }
        for row in rows {
            if let known = loaded[row.id], known.search == row.search, known.channelFilter == channelFilter {
                if items[row.id] == nil { items[row.id] = known.items }
                if !isForced, (0..<Self.lifetime).contains(now.timeIntervalSince(known.date)) { continue }
            }
            let found = try? await search(row)
            // Meanwhile something was switched off, the later call loads the rows again
            guard channelFilter == wantedFilter else { return }
            guard let found else { continue }
            loaded[row.id] = Loaded(search: row.search, channelFilter: channelFilter, date: now, items: found)
            items[row.id] = found
            save()
        }
    }

    /// Only a copy, without it the rows are searched again.
    private func save() {
        try? JSONEncoder().encode(loaded).write(to: file, options: .atomic)
    }
}

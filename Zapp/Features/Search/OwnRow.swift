import Combine
import Foundation

/// A row of home that the user has made: a saved search or a collection.
struct OwnRow: Identifiable, Equatable {
    struct Search: Codable, Equatable {
        var query: String
        var limits: SearchLimits
        var order: SortOrder
        /// The tab of the catalog search, nil for a search of the classic mode.
        var tab: SearchFilter?
    }

    static let itemCount = 24

    var id = UUID()
    var name: String
    /// Nil for the row of a collection.
    var search: Search?
    var collectionId: UUID?
    /// As it was read, with what only the other app knows, for example "only with subtitles".
    var original: JSONValue?
}

extension OwnRow: Codable {
    /// The fields of this app.
    private struct Fields: Codable {
        let id: UUID
        let name: String
        let search: Search?
        let collectionId: UUID?
    }

    init(from decoder: any Decoder) throws {
        let fields = try Fields(from: decoder)
        self.init(
            id: fields.id, name: fields.name, search: fields.search, collectionId: fields.collectionId,
            original: try JSONValue(from: decoder)
        )
    }

    func encode(to encoder: any Encoder) throws {
        let fields = Fields(id: id, name: name, search: search, collectionId: collectionId)
        let current = try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(fields))
        try (original?.updated(with: current) ?? current).encode(to: encoder)
    }
}

/// The classic search finds videos that have no page in the catalog.
enum OwnRowItems: Codable {
    case catalog([CatalogItem])
    case mediathek([MediathekShow])
}

extension OwnRow {
    /// Fills the row on home. Throws if the search could not be asked.
    func load(catalog: CatalogRepository) async throws -> OwnRowItems {
        // The shows of a collection are already there
        guard let search else { return .mediathek([]) }
        if let tab = search.tab {
            let found = try await catalog.search(search.query).matching(tab, search.limits, order: search.order)
            return .catalog(Array(found.prefix(Self.itemCount)))
        }
        let channelFilter = AppSettings.shared.channelFilter
        let request = MediathekSearchModel.Request(
            query: search.query, limits: search.limits, order: search.order, channelFilter: channelFilter
        )
        guard let query = MediathekSearchModel.apiRequest(request, offset: 0, size: Self.itemCount) else { return .mediathek([]) }
        let result = try await MediathekSearchModel.askServer(query)
        return .mediathek(result.results.filter { channelFilter.shows(channelNamed: $0.channel) })
    }
}

/// The own rows of one profile. The storage is handed in from outside.
@MainActor
final class OwnRowStore: ObservableObject {
    static let maximumCount = 10

    @Published private(set) var rows: [OwnRow] {
        didSet {
            changes.note(from: oldValue.keyed(by: \.id.uuidString), to: rows.keyed(by: \.id.uuidString))
            defaults.saveJSON(rows, forKey: key)
        }
    }

    let changes: ListChanges
    private let defaults: UserDefaults
    private let key = "ownRows"

    /// The changes belong to this device, so they are not kept with the settings, which are part of the backup of the system.
    init(defaults: UserDefaults, changesIn storage: (any ListStorage)? = nil) {
        self.defaults = defaults
        changes = ListChanges(SyncList.ownRows, storage: storage ?? defaults)
        rows = defaults.loadJSON(forKey: key) ?? []
    }

    var isFull: Bool { rows.count >= Self.maximumCount }

    /// Without a name the row is called like its search text.
    func add(_ search: OwnRow.Search, name: String) {
        guard !isFull else { return }
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        rows.append(OwnRow(name: name.isEmpty ? search.query : name, search: search))
        UsageReporter.shared.record(.feature(.ownRowSaved))
    }

    func row(of collectionId: UUID) -> OwnRow? {
        rows.first { $0.collectionId == collectionId }
    }

    /// Shows a collection on home or takes it off again.
    func toggle(_ collection: ShowCollection) {
        if let row = row(of: collection.id) {
            delete(row.id)
        } else if !isFull {
            rows.append(OwnRow(name: collection.name, collectionId: collection.id))
        }
    }

    /// Adds rows of a backup that are not known yet, as long as there is room.
    func add(_ others: [OwnRow]) {
        let known = Set(rows.map(\.id))
        // Other devices can have brought more than there is room for, those stay
        rows += others.filter { !known.contains($0.id) }.prefix(max(0, Self.maximumCount - rows.count))
    }

    /// Rows of other devices, new ones at the end.
    func bring(_ others: [OwnRow], removing ids: Set<String>) {
        var changed = rows.filter { !ids.contains($0.id.uuidString) }
        for row in others {
            if let index = changed.firstIndex(where: { $0.id == row.id }) {
                changed[index] = row
            } else {
                changed.append(row)
            }
        }
        rows = changed
    }

    func rename(_ id: OwnRow.ID, to name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let index = rows.firstIndex(where: { $0.id == id }) else { return }
        rows[index].name = name
    }

    func delete(_ id: OwnRow.ID) {
        rows.removeAll { $0.id == id }
    }
}

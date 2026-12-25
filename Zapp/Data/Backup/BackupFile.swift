import Foundation

/// The file that both apps write and read.
struct BackupFile: Codable {
    nonisolated enum ReadError: Error {
        case broken, newer
    }

    static let format = "zapp-backup"
    /// Goes up as soon as an app with the old number could not read the file any more.
    static let version = 1

    private(set) var format = BackupFile.format
    private(set) var version = BackupFile.version
    let createdAt: Date
    let device: [String: SettingValue]
    let profiles: [BackupProfile]

    init(createdAt: Date, device: [String: SettingValue], profiles: [BackupProfile]) {
        self.createdAt = createdAt
        self.device = device
        self.profiles = profiles
    }

    /// Reads everything before anything is changed. Entries with impossible numbers are left out.
    init(data: Data) throws {
        guard let head = try? JSONDecoder().decode(BackupHead.self, from: data), head.format == Self.format else { throw ReadError.broken }
        guard head.version <= Self.version else { throw ReadError.newer }
        guard let file = try? JSONDecoder.withDates.decode(BackupFile.self, from: data), !file.profiles.isEmpty else { throw ReadError.broken }
        let profiles = file.profiles.map { profile in
            var profile = profile
            profile.progress.removeAll { !$0.isPlausible }
            profile.history.removeAll { !$0.isPlausible }
            if profile.isKids { profile.removeClassicSearch() }
            return profile
        }
        self.init(createdAt: file.createdAt, device: file.device, profiles: profiles)
    }

    func data() throws -> Data {
        try JSONEncoder.withDates.encode(self)
    }
}

/// The part that every version has.
private struct BackupHead: Decodable {
    let format: String
    let version: Int
}

struct BackupProfile: Codable {
    let name: String
    let picture: String
    let isKids: Bool
    let settings: [String: SettingValue]
    var ownRows: [OwnRow]
    /// Last added first.
    var saved: [SavedTitle]
    /// Last played first.
    var progress: [BackupProgress]
    /// Last one first.
    var history: [HistoryEntry]
    /// Last one first. Missing if there are none.
    var followed: [CatalogItem]?
    /// The oldest one first. Missing if there are none.
    var collections: [ShowCollection]?
}

extension BackupProfile {
    /// Nobody knows for which age the videos of the classic search are.
    mutating func removeClassicSearch() {
        ownRows.removeAll { $0.search != nil && $0.search?.tab == nil }
        saved.removeAll { $0.item == nil }
        progress.removeAll { $0.show.catalogItem == nil }
        history.removeAll { $0.show.catalogItem == nil }
        collections = collections?.map { collection in
            var collection = collection
            collection.shows.removeAll { $0.item == nil }
            return collection
        }
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decode(String.self, forKey: .name)
        picture = try container.decode(String.self, forKey: .picture)
        isKids = try container.decode(Bool.self, forKey: .isKids)
        settings = try container.decode([String: SettingValue].self, forKey: .settings)
        ownRows = try container.decode([OwnRow].self, forKey: .ownRows)
        saved = try container.decodeKnown([SavedTitle].self, forKey: .saved)
        progress = try container.decode([BackupProgress].self, forKey: .progress)
        history = try container.decode([HistoryEntry].self, forKey: .history)
        followed = container.contains(.followed) ? try container.decodeKnown([CatalogItem].self, forKey: .followed) : nil
        collections = try container.decodeIfPresent([ShowCollection].self, forKey: .collections)
    }
}

nonisolated struct BackupProgress: Codable, Sendable {
    let show: MediathekShow
    let position: Double
    let duration: Double
    let playedAt: Date
}

/// A stored setting: on or off, a number or a text.
nonisolated enum SettingValue: Codable, Equatable, Sendable {
    case flag(Bool)
    case number(Int)
    case text(String)

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let flag = try? container.decode(Bool.self) {
            self = .flag(flag)
        } else if let number = try? container.decode(Int.self) {
            self = .number(number)
        } else {
            self = .text(try container.decode(String.self))
        }
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .flag(let flag): try container.encode(flag)
        case .number(let number): try container.encode(number)
        case .text(let text): try container.encode(text)
        }
    }
}

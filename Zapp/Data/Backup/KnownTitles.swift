import Foundation

nonisolated extension KeyedDecodingContainer {
    /// Leaves out titles of a broadcaster that this version of the app does not know. Everything else that is wrong is an error.
    func decodeKnown<Title: Decodable>(_ type: [Title].Type, forKey key: Key) throws -> [Title] {
        try decode([PossiblyUnknown<Title>].self, forKey: key).compactMap(\.title)
    }
}

private nonisolated struct PossiblyUnknown<Title: Decodable>: Decodable {
    let title: Title?

    init(from decoder: any Decoder) throws {
        do {
            title = try Title(from: decoder)
        } catch DecodingError.dataCorrupted(let context) where ["source", "kind"].contains(context.codingPath.last?.stringValue) {
            title = nil
        }
    }
}

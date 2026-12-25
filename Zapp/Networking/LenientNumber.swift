import Foundation

/// MediathekViewWeb sends a length as number or as text.
nonisolated struct LenientNumber: Decodable, Sendable {
    let value: Int?

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        value = if let number = try? container.decode(Int.self) { number } else { Int(try container.decode(String.self)) }
    }
}

import Foundation
import OSLog

/// A list of an answer without the entries that can not be read, so one broken entry does not lose a whole page.
nonisolated struct LenientList<Element: Decodable & Sendable>: Decodable, Sendable {
    let elements: [Element]

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        elements = try container.decode([Entry].self).compactMap(\.element)
    }

    /// Never fails, so the list always moves on to the next entry.
    private nonisolated struct Entry: Decodable {
        let element: Element?

        init(from decoder: any Decoder) {
            do {
                element = try Element(from: decoder)
            } catch {
                let logger = Logger(subsystem: "com.yonn2222.Zapp", category: "LenientList")
                logger.error("Left out an unreadable entry: \(String(describing: error))")
                element = nil
            }
        }
    }
}

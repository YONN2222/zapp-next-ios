import Foundation

/// The data a page of ORF ON was rendered from. It is in one script tag as a flat list,
/// in which objects and lists only hold the positions of their values.
nonisolated struct OrfPageData {
    /// Far deeper than the data of a page, only ends a reference to itself.
    private static let maxDepth = 30

    /// The answers the page was built from, in no particular order.
    private let blocks: [Any]

    init(html: Data) throws {
        let page = String(decoding: html, as: UTF8.self)
        guard let script = page.range(of: "id=\"__NUXT_DATA__\""),
              let start = page.range(of: ">", range: script.upperBound..<page.endIndex),
              let end = page.range(of: "</script>", range: start.upperBound..<page.endIndex) else {
            throw OrfError.noPageData
        }
        let json = Data(page[start.upperBound..<end.lowerBound].utf8)
        guard let table = try JSONSerialization.jsonObject(with: json) as? [Any],
              let root = Self.resolve(0, in: table, depth: 0) as? [String: Any],
              let data = root["data"] as? [String: Any] else {
            throw OrfError.noPageData
        }
        blocks = Array(data.values)
    }

    /// The lanes of the home page in the order the website shows them.
    func lanes() throws -> [OrfLane] {
        let lists = blocks.compactMap { $0 as? [[String: Any]] }.filter { $0.first?["layout"] != nil }
        return try lists.flatMap { try Self.decode(LenientList<OrfLane>.self, from: $0).elements }
    }

    /// The lists of entries, for example one lane or the episodes of a series.
    func entryLists() throws -> [OrfList] {
        try objects(with: "items").map { try Self.decode(OrfList.self, from: $0) }
    }

    /// The first single entry that has this field, for example `sources` for a video.
    func entry(with field: String) throws -> OrfEntry? {
        try objects(with: field).first.map { try Self.decode(OrfEntry.self, from: $0) }
    }

    private func objects(with field: String) -> [[String: Any]] {
        blocks.compactMap { $0 as? [String: Any] }.filter { $0[field] != nil }
    }

    private static func decode<Value: Decodable>(_ type: Value.Type, from object: Any) throws -> Value {
        try JSONDecoder().decode(type, from: JSONSerialization.data(withJSONObject: object))
    }

    private static func resolve(_ position: Int, in table: [Any], depth: Int) -> Any {
        guard table.indices.contains(position), depth < maxDepth else { return NSNull() }
        let value = table[position]
        let next = { (reference: Any) in
            Self.resolve(reference as? Int ?? -1, in: table, depth: depth + 1)
        }

        if let object = value as? [String: Any] {
            return object.mapValues(next)
        }
        if let list = value as? [Any] {
            // A list that starts with a text, like ["Reactive", 5], only says how the page uses a value
            if list.first is String {
                return list.count > 1 ? next(list[1]) : NSNull()
            }
            return list.map(next)
        }
        return value
    }
}

import Foundation

/// Any JSON. For fields that only the other app or a newer one knows, so they are not lost on the way through this one.
nonisolated enum JSONValue: Codable, Equatable, Sendable {
    case object([String: JSONValue])
    case list([JSONValue])
    case text(String)
    case flag(Bool)
    case whole(Int)
    case number(Double)
    case null

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let object = try? container.decode([String: JSONValue].self) {
            self = .object(object)
        } else if let list = try? container.decode([JSONValue].self) {
            self = .list(list)
        } else if let text = try? container.decode(String.self) {
            self = .text(text)
        } else if let flag = try? container.decode(Bool.self) {
            self = .flag(flag)
        } else if let whole = try? container.decode(Int.self) {
            self = .whole(whole)
        } else {
            self = .number(try container.decode(Double.self))
        }
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .object(let object): try container.encode(object)
        case .list(let list): try container.encode(list)
        case .text(let text): try container.encode(text)
        case .flag(let flag): try container.encode(flag)
        case .whole(let whole): try container.encode(whole)
        case .number(let number): try container.encode(number)
        case .null: try container.encodeNil()
        }
    }

    /// The other value wins wherever both have one.
    func updated(with other: JSONValue) -> JSONValue {
        guard case .object(let object) = self, case .object(let changes) = other else { return other }
        return .object(object.merging(changes) { $0.updated(with: $1) })
    }
}

nonisolated extension JSONValue {
    /// Much faster than a decoder for a large file, and 5.0 does not become 5. Throws if anything is not correct JSON.
    init(data: Data) throws {
        self.init(parsed: try JSONSerialization.jsonObject(with: data))
    }

    /// What the backup file would contain for this value.
    init(encoding value: some Encodable) throws {
        try self.init(data: JSONEncoder.withDates.encode(value))
    }

    private init(parsed: Any) {
        if let object = parsed as? [String: Any] {
            self = .object(object.mapValues { JSONValue(parsed: $0) })
        } else if let list = parsed as? [Any] {
            self = .list(list.map { JSONValue(parsed: $0) })
        } else if let text = parsed as? String {
            self = .text(text)
        } else if let number = parsed as? NSNumber {
            self = JSONValue(number)
        } else {
            self = .null
        }
    }

    private init(_ number: NSNumber) {
        if CFGetTypeID(number) == CFBooleanGetTypeID() {
            self = .flag(number.boolValue)
        } else if !CFNumberIsFloatType(number), let whole = Int(exactly: number) {
            self = .whole(whole)
        } else {
            self = .number(number.doubleValue)
        }
    }

    func decoded<Value: Decodable>(as type: Value.Type) throws -> Value {
        try JSONDecoder.withDates.decode(type, from: JSONEncoder().encode(self))
    }

    var asObject: [String: JSONValue]? {
        if case .object(let object) = self { object } else { nil }
    }

    var asText: String? {
        if case .text(let text) = self { text } else { nil }
    }

    var asFlag: Bool? {
        if case .flag(let flag) = self { flag } else { nil }
    }
}

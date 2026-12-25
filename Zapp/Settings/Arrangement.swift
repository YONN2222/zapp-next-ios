import Foundation

/// Order and hidden entries of a list the user can arrange. Only says something about the keys it knows.
struct Arrangement: RawRepresentable, Equatable {
    private var order: [String] = []
    private(set) var hidden: Set<String> = []

    init(hidden: Set<String> = []) {
        self.hidden = hidden
    }

    /// One key per line, hidden ones start with a minus.
    init(rawValue: String) {
        for line in rawValue.split(separator: "\n") {
            let key = String(line.dropFirst())
            order.append(key)
            if line.hasPrefix("-") { hidden.insert(key) }
        }
    }

    var rawValue: String {
        order.map { (hidden.contains($0) ? "-" : "+") + $0 }.joined(separator: "\n")
    }

    /// All keys in the order of the user. Unknown to the user means: next to its neighbour in the default order.
    func ordered(_ keys: [String]) -> [String] {
        var result = order.filter(keys.contains)
        for (index, key) in keys.enumerated() where !result.contains(key) {
            let neighbour = index > 0 ? result.firstIndex(of: keys[index - 1]) : nil
            result.insert(key, at: neighbour.map { $0 + 1 } ?? 0)
        }
        return result
    }

    func visible(_ keys: [String]) -> [String] {
        ordered(keys).filter { !hidden.contains($0) }
    }

    /// Like `onMove` of a list.
    mutating func move(_ keys: [String], from source: IndexSet, to destination: Int) {
        var keys = ordered(keys)
        let moved = source.map { keys[$0] }
        let target = destination - source.count { $0 < destination }
        for index in source.reversed() { keys.remove(at: index) }
        keys.insert(contentsOf: moved, at: target)
        order = keys
    }

    /// Moves within a part of the list. The others keep their places.
    mutating func move(_ part: [String], of keys: [String], from source: IndexSet, to destination: Int) {
        var moved = Arrangement(rawValue: part.map { "+" + $0 }.joined(separator: "\n"))
        moved.move(part, from: source, to: destination)
        var next = moved.order.makeIterator()
        order = ordered(keys).map { part.contains($0) ? next.next() ?? $0 : $0 }
    }

    mutating func setHidden(_ isHidden: Bool, _ key: String, of keys: [String]) {
        order = ordered(keys)
        if isHidden { hidden.insert(key) } else { hidden.remove(key) }
    }
}

/// Own texts by key, for example names of channels.
struct TextTable: RawRepresentable, Equatable {
    var texts: [String: String] = [:]

    init(_ texts: [String: String] = [:]) {
        self.texts = texts
    }

    /// One "key=text" per line.
    init(rawValue: String) {
        for line in rawValue.split(separator: "\n") {
            let parts = line.split(separator: "=", maxSplits: 1)
            if parts.count == 2 { texts[String(parts[0])] = String(parts[1]) }
        }
    }

    var rawValue: String {
        texts.map { "\($0)=\($1.replacing("\n", with: " "))" }.sorted().joined(separator: "\n")
    }
}

/// Several choices of one setting.
struct KeySet: RawRepresentable, Equatable {
    var keys: Set<String>

    init(_ keys: Set<String> = []) {
        self.keys = keys
    }

    init(rawValue: String) {
        keys = Set(rawValue.split(separator: "\n").map(String.init))
    }

    var rawValue: String { keys.sorted().joined(separator: "\n") }
}

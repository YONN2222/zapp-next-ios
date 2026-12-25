import Foundation

/// Our channels and every name the sources use for them. Both apps share the table.
nonisolated struct ChannelTable: Decodable, Sendable {
    nonisolated struct Mediathek: Decodable, Sendable {
        /// Raw value of the `Broadcaster` if the app can ask it.
        let key: String
        let name: String
        let channels: [Entry]
    }

    nonisolated struct Entry: Decodable, Sendable {
        let key: String
        let name: String
        /// Lower case.
        let names: Set<String>
        /// Ids of the live channels.
        let live: Set<String>
    }

    let mediatheken: [Mediathek]

    static let shared: ChannelTable = {
        guard let url = Bundle.main.url(forResource: "source-channels", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let table = try? JSONDecoder().decode(ChannelTable.self, from: data) else {
            fatalError("source-channels.json is missing or broken")
        }
        return table
    }()

    /// Mediathek and channel of a name, nil for names nobody has entered yet.
    func find(name: String) -> (mediathek: String, channel: String)? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return find { $0.names.contains(name) }
    }

    /// False for "Das Erste" in the ZDF Mediathek, true for channels nobody knows.
    func isOwnChannel(_ name: String, of broadcaster: Broadcaster) -> Bool {
        find(name: name).map { $0.mediathek == broadcaster.rawValue } ?? true
    }

    /// "Das Erste" for "ARD", unknown names stay as they are.
    func name(ofChannelNamed name: String) -> String {
        guard let key = find(name: name) else { return name }
        return mediatheken.flatMap(\.channels).first { $0.key == key.channel }?.name ?? name
    }

    func find(liveId: String) -> (mediathek: String, channel: String)? {
        find { $0.live.contains(liveId) }
    }

    private func find(where isWanted: (Entry) -> Bool) -> (mediathek: String, channel: String)? {
        for mediathek in mediatheken {
            if let channel = mediathek.channels.first(where: isWanted) {
                return (mediathek.key, channel.key)
            }
        }
        return nil
    }
}

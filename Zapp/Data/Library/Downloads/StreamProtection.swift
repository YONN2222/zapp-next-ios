import Foundation

/// Finds out whether a stream is protected. Some only say so in the playlist of a picture, not in the main one.
nonisolated enum StreamProtection {
    /// `bitRate` is the peak of the chosen picture. Without a match the first one is checked.
    static func isProtected(_ address: URL, bitRate: Double?, client: HTTPClient) async throws -> Bool {
        let main = String(decoding: try await client.get(address), as: UTF8.self)
        if hasProtectionKey(main) { return true }
        // A stream without a choice of pictures has the parts right here
        guard let picture = picture(in: main, bitRate: bitRate), let url = URL(string: picture, relativeTo: address) else { return false }
        return hasProtectionKey(String(decoding: try await client.get(url), as: UTF8.self))
    }

    /// Simple encryption has no format or "identity", and its key is there for everybody.
    static func hasProtectionKey(_ playlist: String) -> Bool {
        playlist.split(whereSeparator: \.isNewline).contains { line in
            guard line.hasPrefix("#EXT-X-KEY:") || line.hasPrefix("#EXT-X-SESSION-KEY:"), !line.contains("METHOD=NONE") else { return false }
            return line.contains("URI=\"skd:") || line.contains("KEYFORMAT=\"") && !line.contains("KEYFORMAT=\"identity\"")
        }
    }

    /// The address below the description of the picture.
    static func picture(in playlist: String, bitRate: Double?) -> String? {
        let lines = playlist.split(whereSeparator: \.isNewline).map(String.init)
        let pictures = lines.indices.filter { lines[$0].hasPrefix("#EXT-X-STREAM-INF:") }.compactMap { index in
            lines[(index + 1)...].first { !$0.hasPrefix("#") }.map { (description: lines[index], address: $0) }
        }
        let chosen = pictures.first { picture in
            guard let bitRate, let found = picture.description.firstMatch(of: #/[:,]BANDWIDTH=(\d+)/#) else { return false }
            return Double(found.1) == bitRate
        }
        return (chosen ?? pictures.first)?.address
    }
}

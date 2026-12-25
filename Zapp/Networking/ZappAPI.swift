import Foundation

/// The server of MediathekView with stream addresses and running shows.
nonisolated struct ZappAPI: Sendable {
    private static let address = "https://api.zapp.mediathekview.de/v1/"

    private struct ChannelInfo: Decodable { let streamUrl: String }
    private struct Answer: Decodable { let shows: [Show]? }

    private struct Show: Decodable {
        let title: String
        let description: String?
        let startTime: String?
        let endTime: String?
    }

    var client = HTTPClient.live

    func streamAddresses() async throws -> [String: String] {
        let answer: [String: ChannelInfo] = try await client.decoded(from: Self.address + "channelInfoList")
        return answer.mapValues(\.streamUrl)
    }

    /// Nil if the server knows no show with times.
    func currentShow(of channelId: String) async throws -> Broadcast? {
        let answer: Answer = try await client.decoded(from: Self.address + "shows/" + channelId)
        guard let show = answer.shows?.first, let start = Date(iso: show.startTime), let end = Date(iso: show.endTime),
              start < end else { return nil }
        // Some texts contain tags like <br/>
        let description = show.description?.replacing(#/<[^>]+>/#, with: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return Broadcast(title: show.title, start: start, end: end, description: description)
    }
}

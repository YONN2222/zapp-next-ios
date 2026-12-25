import Foundation

/// The requests to SRF. No key or login is needed.
nonisolated struct SrfAPI: Sendable {
    private static let layerUrl = "https://il.srgssr.ch/integrationlayer/2.0"
    private static let playUrl = "https://www.srf.ch/play/v3/api/srf/production"

    let client: HTTPClient

    /// `name` is "trending" or "latestEpisodes".
    func mediaList(_ name: String) async throws -> SrfMediaList {
        // More than a row shows, because variants are left out afterwards
        try await client.decoded(from: "\(Self.layerUrl)/srf/mediaList/video/\(name)?pageSize=40")
    }

    func shows() async throws -> SrfShowList {
        try await client.decoded(from: "\(Self.playUrl)/shows?onlyActiveShows=true")
    }

    func episodes(ofShow showId: String, pageSize: Int) async throws -> SrfEpisodeComposition {
        let urn = "urn:srf:show:tv:\(showId)"
        return try await client.decoded(from: "\(Self.layerUrl)/episodeComposition/latestByShow/byUrn/\(urn)?pageSize=\(pageSize)")
    }

    /// A following page of episodes. The address comes from the previous page.
    func episodes(at address: String) async throws -> SrfEpisodeComposition {
        try await client.decoded(from: address)
    }

    func mediaComposition(videoId: String) async throws -> SrfMediaComposition {
        try await client.decoded(from: "\(Self.layerUrl)/mediaComposition/byUrn/urn:srf:video:\(videoId).json")
    }

    func searchShows(_ query: String) async throws -> SrfSearchResult {
        let address = URL(string: "\(Self.layerUrl)/srf/searchResultShowList")?.setting(["q": query, "pageSize": "24"])
        return try await client.decoded(from: address?.absoluteString ?? "")
    }
}

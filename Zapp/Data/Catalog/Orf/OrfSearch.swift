import Foundation

/// Finds videos of ORF at MediathekViewWeb, because the search of the website needs its login data.
nonisolated enum OrfSearch {
    private struct Answer: Decodable {
        struct Result: Decodable { let results: LenientList<Video> }
        let result: Result
    }

    private struct Video: Decodable, Sendable {
        let title: String
        let topic: String
        let description: String?
        let duration: LenientNumber?
        let url_website: String
        let url_video: String
    }

    static func request(_ query: String) throws -> URLRequest {
        guard let url = URL(string: "https://mediathekviewweb.de/api/query") else { throw URLError(.badURL) }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("text/plain", forHTTPHeaderField: "Content-Type")
        var body = MediathekQueryRequest(queries: [
            .init(fields: ["title", "topic"], query: query), .init(fields: ["channel"], query: "ORF")
        ])
        // Without a field the server orders by relevance
        body.sortBy = nil
        request.httpBody = try JSONEncoder().encode(body)
        return request
    }

    static func items(from data: Data) throws -> [CatalogItem] {
        try JSONDecoder().decode(Answer.self, from: data).result.results.elements.compactMap(item)
    }

    /// Nil for variants and for videos without a page at ORF ON.
    private static func item(_ video: Video) -> CatalogItem? {
        guard let id = video.url_website.firstMatch(of: #/on\.orf\.at/video/(\d+)/#)?.1,
              !OrfCatalogMapping.isVariant(video.title), !video.title.contains("(ÖGS)") else { return nil }
        return CatalogItem(
            id: String(id),
            source: .orf,
            kind: .video,
            title: video.title,
            subtitle: video.topic == video.title ? nil : video.topic,
            description: video.description,
            channel: "ORF",
            durationSeconds: video.duration?.value,
            // The folder of the file tells where it plays
            countryLimit: video.url_video.contains("/cms-austria") ? OrfCatalogMapping.onlyAustria : nil
        )
    }
}

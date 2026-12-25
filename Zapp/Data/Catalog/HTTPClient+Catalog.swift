import Foundation

nonisolated extension HTTPClient {
    /// Reads the answer away from the caller, pages are large.
    @concurrent
    func decoded<Answer: Decodable & Sendable>(from address: String) async throws -> Answer {
        guard let url = URL(string: address) else { throw URLError(.badURL) }
        return try JSONDecoder().decode(Answer.self, from: await get(url))
    }

    /// The answers only name the allowed countries, the stream itself tells whether it can be played here.
    func checkRegion(ofStream address: URL?) async throws {
        guard let address else { return }
        do {
            _ = try await get(address)
        } catch let error as StatusError where [403, 451].contains(error.statusCode) {
            throw VideoBlockedError.region
        }
    }
}

nonisolated extension URL {
    /// The address with these query parameters, replacing the ones it already has.
    func setting(_ parameters: KeyValuePairs<String, String>) -> URL {
        let names = parameters.map(\.key)
        var components = URLComponents(url: self, resolvingAgainstBaseURL: false) ?? URLComponents()
        let kept = (components.queryItems ?? []).filter { !names.contains($0.name) }
        components.queryItems = kept + parameters.map { URLQueryItem(name: $0.key, value: $0.value) }
        // URLComponents leaves "+" as it is, the servers would read it as a space
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return components.url ?? self
    }
}

nonisolated extension Date {
    /// Times of the broadcasters come with and without fractions of a second. The formatter only reads one of both.
    init?(iso text: String?) {
        guard let text, let date = ISO8601DateFormatter().date(from: text.replacing(#/\.\d+/#, with: "")) else { return nil }
        self = date
    }
}

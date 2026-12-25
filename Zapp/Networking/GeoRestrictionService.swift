import Foundation

/// Knows in which country the device is. ARTE names it in the answer for its live stream, so nobody else has to be asked.
actor GeoRestrictionService {
    static let shared = GeoRestrictionService()

    /// Also stored if nobody has said anything, so a failure is not repeated at once.
    private struct Answer: Codable {
        let country: String?
        let askedAt: Date
        var network: String
    }

    private static let lifetime: TimeInterval = 24 * 3600
    /// After a failure or in another network.
    private static let shortestPause: TimeInterval = 3600
    private static let key = "country"

    private let client: HTTPClient
    private let defaults: UserDefaults
    private let network: @Sendable () async -> String
    private var loading: Task<String?, Never>?

    init(
        client: HTTPClient = .live, defaults: UserDefaults = .standard,
        network: @escaping @Sendable () async -> String = { NetworkMonitor.shared.network }
    ) {
        self.client = client
        self.defaults = defaults
        self.network = network
    }

    /// Nil if nobody knows. Then nothing is left out and nobody is warned.
    func currentCountryCode(now: Date = Date()) async -> String? {
        let network = await network()
        if let loading { return await loading.value }
        if var known = stored() {
            // Shortly after the start of the app the network is not known yet
            if known.network.isEmpty, !network.isEmpty {
                known.network = network
                store(known)
            }
            let isSameNetwork = network.isEmpty || known.network == network
            let pause = known.country != nil && isSameNetwork ? Self.lifetime : Self.shortestPause
            if (0..<pause).contains(now.timeIntervalSince(known.askedAt)) { return known.country }
        }

        let client = client
        let task = Task { () -> String? in
            do {
                let config = try await withTimeout(.seconds(5)) { try await ArteAPI(client: client).playerConfig("LIVE") }
                let country = config.data?.attributes?.restriction?.geoblocking?.userCountryCode?.uppercased()
                store(Answer(country: country, askedAt: now, network: network))
                return country
            } catch {
                // Without internet nobody was asked
                if (error as? URLError)?.code != .notConnectedToInternet {
                    store(Answer(country: nil, askedAt: now, network: network))
                }
                return nil
            }
        }
        loading = task
        let country = await task.value
        loading = nil
        return country
    }

    private func stored() -> Answer? {
        defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(Answer.self, from: $0) }
    }

    private func store(_ answer: Answer) {
        defaults.set(try? JSONEncoder().encode(answer), forKey: Self.key)
    }
}

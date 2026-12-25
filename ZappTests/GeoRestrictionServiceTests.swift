import Foundation
import Testing
@testable import Zapp

struct GeoRestrictionServiceTests {
    private actor Server {
        private(set) var addresses: [String] = []
        private var country: String?
        private var error: any Error = HTTPClient.StatusError(statusCode: 429)
        private(set) var network = "en"

        func set(country: String?) { self.country = country }
        func set(error: any Error) { self.error = error }
        func set(network: String) { self.network = network }

        func load(_ request: URLRequest) throws -> Data {
            addresses.append(request.url?.absoluteString ?? "")
            guard let country else { throw error }
            let recorded = String(decoding: try Fixture.data("arte-config-live"), as: UTF8.self)
            return Data(recorded.replacing(#""userCountryCode": "DE""#, with: #""userCountryCode": "\#(country)""#).utf8)
        }
    }

    private let server = Server()
    private let defaults = UserDefaults(suiteName: UUID().uuidString)!
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    /// A new one is the next start of the app.
    private func service() -> GeoRestrictionService {
        GeoRestrictionService(client: HTTPClient { [server] in try await server.load($0) }, defaults: defaults) { [server] in await server.network }
    }

    @Test func theCountryComesFromArteAndCountsForADay() async {
        await server.set(country: "DE")
        #expect(await service().currentCountryCode(now: start) == "DE")
        #expect(await server.addresses == ["https://api.arte.tv/api/player/v2/config/de/LIVE"])

        await server.set(country: "at")
        #expect(await service().currentCountryCode(now: start + 23 * 3600) == "DE")
        #expect(await service().currentCountryCode(now: start + 24 * 3600) == "AT")
        #expect(await server.addresses.count == 2)
    }

    @Test func anotherNetworkIsAskedAgainButOnlyOnceAnHour() async {
        await server.set(country: "DE")
        // Not known yet right after the start
        await server.set(network: "")
        #expect(await service().currentCountryCode(now: start) == "DE")
        await server.set(network: "en")
        #expect(await service().currentCountryCode(now: start + 3700) == "DE")
        #expect(await server.addresses.count == 1)

        await server.set(country: "CH")
        await server.set(network: "en,utun")
        #expect(await service().currentCountryCode(now: start + 3500) == "DE")
        #expect(await service().currentCountryCode(now: start + 3700) == "CH")
        await server.set(network: "pdp_ip")
        #expect(await service().currentCountryCode(now: start + 3800) == "CH")
        #expect(await server.addresses.count == 2)
    }

    @Test func afterARefusalTheCountryIsUnknownForAnHour() async {
        for _ in 0..<5 { #expect(await service().currentCountryCode(now: start) == nil) }
        #expect(await server.addresses.count == 1)
        await server.set(country: "DE")
        #expect(await service().currentCountryCode(now: start + 3599) == nil)
        #expect(await service().currentCountryCode(now: start + 3600) == "DE")
    }

    @Test func withoutInternetNobodyWasAsked() async {
        await server.set(error: URLError(.notConnectedToInternet))
        #expect(await service().currentCountryCode(now: start) == nil)
        await server.set(country: "DE")
        #expect(await service().currentCountryCode(now: start + 5) == "DE")
    }

    /// Home, ORF and the warning ask at the same time.
    @Test func severalAtOnceMakeOneRequest() async {
        await server.set(country: "DE")
        let service = service()
        await withTaskGroup(of: String?.self) { group in
            for _ in 0..<5 { group.addTask { await service.currentCountryCode(now: start) } }
            for await country in group { #expect(country == "DE") }
        }
        #expect(await server.addresses.count == 1)
    }

    @MainActor
    @Test func theWarningComesOnceAndNeverWithoutACountry() async throws {
        var country: String?
        let check = GeoRestrictionCheck(defaults: defaults) { country }
        func run(_ start: () -> Void) async throws {
            start()
            try await Task.sleep(for: .milliseconds(50))
        }
        try await run(check.restart)
        #expect(!check.showsWarning)
        country = "DE"
        try await run(check.check)
        #expect(!check.showsWarning)
        country = "FR"
        check.check()
        try await wait { check.showsWarning }
        #expect(!check.regionName.isEmpty)
        check.acknowledgeWarning()
        try await run(check.check)
        // Opened again within five minutes
        try await run(check.restart)
        #expect(!check.showsWarning)
    }
}

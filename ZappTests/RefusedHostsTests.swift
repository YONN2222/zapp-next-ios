import Foundation
import Testing
@testable import Zapp

@MainActor
struct RefusedHostsTests {
    @Test func aServerThatRefusesIsLeftAlone() async throws {
        let hosts = RefusedHosts()
        let start = Date()
        let refuse: @Sendable (URLRequest) async throws -> Data = { _ in throw HTTPClient.StatusError(statusCode: 429) }
        let answer: @Sendable (URLRequest) async throws -> Data = { _ in Data([1]) }
        func ask(_ host: String = "zdf.test", after seconds: TimeInterval, _ load: @escaping @Sendable (URLRequest) async throws -> Data) async -> Bool {
            let request = URLRequest(url: URL(string: "https://\(host)/page")!)
            return (try? await hosts.load(request, now: { start.addingTimeInterval(seconds) }, with: load)) != nil
        }

        #expect(await !ask(after: 0, refuse))
        // It would answer again, but is not asked
        #expect(await !ask(after: 14, answer))
        #expect(await ask("ard.test", after: 14, answer))
        #expect(await !ask(after: 16, refuse))
        #expect(await !ask(after: 100, answer))
        #expect(await ask(after: 197, answer))
        #expect(await ask(after: 198, answer))
    }

    /// The server names a shorter time, and an answer from before the refusal comes late.
    @Test func theRestIsNeverShorter() async throws {
        let hosts = RefusedHosts(), server = Server()
        let start = Date()
        let request = URLRequest(url: URL(string: "https://zdf.test/page")!)
        let late = Task {
            try await hosts.load(request, now: { start }) { _ in
                let answer = try server.answer()
                try await Task.sleep(for: .milliseconds(300))
                return answer
            }
        }
        try await wait { server.requests == 1 }
        _ = try? await hosts.load(request, now: { start }) { _ in throw HTTPClient.StatusError(statusCode: 429, retryAfter: 1) }
        _ = try await late.value

        await #expect(throws: HTTPClient.StatusError.self) {
            try await hosts.load(request, now: { start.addingTimeInterval(14) }) { _ in Data() }
        }
    }

    @Test func aRefusedRowMeansNoPageButABrokenOneIsLeftOut() async throws {
        func load(_ error: any Error & Sendable) async throws -> [Int] {
            try await loadEach([1, 2, 3]) { part in
                if part == 2 { throw error }
                return part
            }
        }
        #expect(try await load(URLError(.cannotParseResponse)) == [1, 3])
        await #expect(throws: URLError.self) { try await loadEach([1, 2]) { _ -> Int in throw URLError(.cannotParseResponse) } }
        await #expect(throws: HTTPClient.StatusError(statusCode: 429)) { try await load(HTTPClient.StatusError(statusCode: 429)) }
    }

    nonisolated private final class Server: @unchecked Sendable {
        var date = Date()
        var refuses = false
        var requests = 0

        func answer() throws -> Data {
            requests += 1
            if refuses { throw HTTPClient.StatusError(statusCode: 429) }
            return Data()
        }
    }

    /// The page stays full without an error, nobody asks in a loop, and opening it again after the rest brings the new rows.
    @Test func homeStaysWhileOneServerRests() async throws {
        func row(_ id: String, _ source: Broadcaster) -> CatalogRow {
            CatalogRow(id: id, title: id, items: (1...4).map { CatalogItem(id: "\(id)\($0)", source: source, kind: .video, title: "\(id) \($0)") })
        }
        let server = Server(), hosts = RefusedHosts()
        let ard = FakeCatalogSource(.ard, rows: [row("ard", .ard)]), zdf = FakeCatalogSource(.zdf, rows: [row("zdf", .zdf)])
        zdf.client = HTTPClient { request in try await hosts.load(request, now: { server.date }) { _ in try server.answer() } }
        let catalog = CatalogRepository(
            sources: [ard, zdf], homeRowsStore: HomeRowsStore(directory: .temporaryDirectory.appending(path: UUID().uuidString)),
            now: { server.date }
        )
        let model = CatalogPageModel(page: .home, catalog: catalog)
        await model.load()
        func titles() -> Set<String> { Set(model.rows.map(\.title)) }
        #expect(titles() == ["ard", "zdf"])

        // An hour later everything is out of date, and ZDF refuses
        server.date += 3600
        server.refuses = true
        ard.rows = [row("ard new", .ard)]
        zdf.rows = [row("zdf new", .zdf)]
        await model.load()
        #expect(titles() == ["ard new", "zdf"] && !model.isLoading && server.requests == 2)

        // Opened again while the server rests, and nothing happens by itself
        server.refuses = false
        server.date += 5
        await model.load()
        #expect(titles() == ["ard new", "zdf"] && server.requests == 2)

        server.date += 15
        await model.load()
        #expect(titles() == ["ard new", "zdf new"] && server.requests == 3)
    }
}

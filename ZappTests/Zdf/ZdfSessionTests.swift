import Foundation
import Testing
@testable import Zapp

struct ZdfSessionTests {
    private static let noResults = ZdfFakeServer.answer("searchDocuments", #"{"results":[]}"#)

    @Test func requestsAtTheSameTimeShareOneLoadOfTheTokens() async throws {
        let server = ZdfFakeServer { _ in Self.noResults }
        let source = server.source

        async let first = source.search("a")
        async let second = source.search("b")
        async let third = source.search("c")
        _ = try await (first, second, third)
        _ = try await source.search("d")

        #expect(await server.homePageLoads == 1)
        #expect(await server.requests.map(\.token) == Array(repeating: "Bearer fake-api-1", count: 4))
    }

    @Test(arguments: [401, 403])
    func rejectedTokensAreReadAgain(statusCode: Int) async throws {
        let server = ZdfFakeServer { request in
            if request.token == "Bearer fake-api-1" {
                throw HTTPClient.StatusError(statusCode: statusCode)
            }
            return Self.noResults
        }

        _ = try await server.source.search("a")

        #expect(await server.homePageLoads == 2)
        #expect(await server.requests.map(\.token) == ["Bearer fake-api-1", "Bearer fake-api-2"])
    }

    @Test func tokensAreOnlyReadAgainOnce() async {
        let server = ZdfFakeServer { _ in throw HTTPClient.StatusError(statusCode: 403) }

        await #expect(throws: HTTPClient.StatusError.self) { try await server.source.search("a") }

        #expect(await server.homePageLoads == 2)
        #expect(await server.requests.count == 2)
    }

    @Test func otherErrorsAreNotRepeated() async {
        let server = ZdfFakeServer { _ in throw HTTPClient.StatusError(statusCode: 500) }

        await #expect(throws: HTTPClient.StatusError.self) { try await server.source.search("a") }

        #expect(await server.homePageLoads == 1)
        #expect(await server.requests.count == 1)
    }

    @Test func expiredTokensAreNotUsedAgain() async throws {
        let server = ZdfFakeServer(expiresAt: "2020-01-01T00:00:00+01:00") { _ in Self.noResults }
        let source = server.source

        _ = try await source.search("a")
        _ = try await source.search("b")

        #expect(await server.homePageLoads == 2)
    }

    @Test func errorsWithoutDataThrow() async {
        let server = ZdfFakeServer { _ in
            Data(#"{"data":{"searchDocuments":null},"errors":[{"message":"Validation error"}]}"#.utf8)
        }

        await #expect(throws: ZdfError.self) { try await server.source.search("a") }
    }

    @Test func homePageWithoutTokensThrows() async {
        let source = ZdfSource(client: HTTPClient { _ in Data("<html></html>".utf8) })

        await #expect(throws: ZdfError.self) { try await source.search("a") }
    }
}

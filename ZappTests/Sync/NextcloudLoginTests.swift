import Foundation
import Testing
@testable import Zapp

@MainActor
final class NextcloudLoginTests {
    private let host = "\(UUID().uuidString.lowercased()).test"
    private var requests: [URLRequest] = []
    /// By path. The last one is given again and again, nil is no connection.
    private var answers: [String: [(status: Int, text: String)?]] = [:]
    private let login = NextcloudLogin(client: FakeServer.client, timeBetweenQuestions: .milliseconds(1), longestWait: .seconds(60))

    init() {
        FakeServer.answer(host) { [unowned self] in try await answer($0) }
    }

    private func answer(_ request: URLRequest) throws -> FakeServer.Answer {
        requests.append(request)
        let path = request.url?.path(percentEncoded: true) ?? ""
        guard var known = answers[path], let next = known.first else { throw URLError(.notConnectedToInternet) }
        if known.count > 1 { known.removeFirst() }
        answers[path] = known
        guard let next else { throw URLError(.notConnectedToInternet) }
        return FakeServer.Answer(status: next.status, body: Data(next.text.utf8))
    }

    private func address(_ path: String = "") throws -> URL {
        try #require(URL(string: "https://\(host)\(path)"))
    }

    private func start(poll: String, login: String) -> String {
        #"{"poll":{"token":"geheimes+Token","endpoint":"\#(poll)/login/v2/poll"},"login":"\#(login)/login/v2/flow/abc"}"#
    }

    private func credentials(_ server: String) -> String {
        #"{"server":"\#(server)","loginName":"lea@example.org","appPassword":"geheim"}"#
    }

    @Test func addressesAreCompletedAndUnsafeOnesRefused() {
        #expect(URL.cloud(" cloud.example.org ")?.absoluteString == "https://cloud.example.org")
        #expect(URL.cloud("HTTPS://lea:pw@example.org:8443/nc?a=1#b")?.absoluteString == "https://example.org:8443/nc")
        for text in ["http://cloud.example.org", "ftp://cloud.example.org", "nicht so", "", "https://"] {
            #expect(URL.cloud(text) == nil, Comment(rawValue: text))
        }
    }

    @Test func oneAddressCanBeTypedInManyWays() {
        let spellings = ["https://example.org/dav", "https://Example.ORG:443/dav/", "https://example.org//dav"]
        #expect(Set(spellings.map { URL(string: $0)?.comparableAddress }).count == 1)
        for other in ["https://example.org/DAV", "https://example.org:8443/dav", "https://example.org"] {
            #expect(URL(string: other)?.comparableAddress != "example.org:443/dav", Comment(rawValue: other))
        }
    }

    @Test func thePasswordOfTheAppAndTheFolderOfTheUserAreFound() async throws {
        let server = "https://\(host)/nc"
        answers["/nc/index.php/login/v2"] = [(200, start(poll: server, login: "https://login.example.org"))]
        // Offline or busy for a moment while the page is open
        answers["/nc/login/v2/poll"] = [(404, "[]"), nil, (429, ""), (503, "<html>"), (200, credentials(server))]
        answers["/nc/ocs/v2.php/cloud/user"] = [(200, #"{"ocs":{"data":{"id":"lea müller"}}}"#)]

        // Copied from the browser
        let session = try await login.start(address("/nc/index.php/apps/dashboard/"))
        #expect(session.loginUrl.absoluteString == "https://login.example.org/login/v2/flow/abc")
        let account = try #require(try await login.waitForAccount(session))

        #expect(account.folderUrl.absoluteString == "\(server)/remote.php/dav/files/lea%20m%C3%BCller")
        #expect([account.name, account.password] == ["lea@example.org", "geheim"])
        #expect(requests[1].httpBody == Data("token=geheimes%2BToken".utf8))
        #expect(requests.last?.value(forHTTPHeaderField: "OCS-APIRequest") == "true")
        #expect(requests.prefix(6).allSatisfy { $0.value(forHTTPHeaderField: "Authorization") == nil })
    }

    @Test func nobodyWaitsForEver() async throws {
        answers["/index.php/login/v2"] = [(200, start(poll: "https://\(host)", login: "https://\(host)"))]
        answers["/login/v2/poll"] = [(404, "[]")]
        var login = login
        login.longestWait = .milliseconds(50)

        #expect(try await login.waitForAccount(login.start(address())) == nil)
    }

    /// Neither the token nor the password may go to another server.
    @Test func addressesOfOtherHostsAreRefused() async throws {
        let good = "https://\(host)"
        for text in [
            start(poll: "http://\(host)", login: good), start(poll: "https://evil.org", login: good),
            start(poll: "\(good):444", login: good), start(poll: good, login: "http://\(host)"), "<html>Willkommen</html>", "{}"
        ] {
            answers["/index.php/login/v2"] = [(200, text)]
            await #expect(throws: SyncProblem.address, Comment(rawValue: text)) { try await self.login.start(self.address()) }
        }
        answers["/index.php/login/v2"] = [(404, "")]
        await #expect(throws: SyncProblem.address) { try await self.login.start(self.address()) }

        answers["/index.php/login/v2"] = [(200, start(poll: good, login: good))]
        answers["/login/v2/poll"] = [(200, credentials("https://evil.org"))]
        let session = try await login.start(address())
        await #expect(throws: SyncProblem.address) { try await self.login.waitForAccount(session) }
    }

    @Test(arguments: [503, nil])
    func aPasswordNobodyCanUseIsGivenBack(status: Int?) async throws {
        answers["/index.php/login/v2"] = [(200, start(poll: "https://\(host)", login: "https://\(host)"))]
        answers["/login/v2/poll"] = [(200, credentials("https://\(host)"))]
        answers["/ocs/v2.php/cloud/user"] = [status.map { ($0, "") }]
        answers["/ocs/v2.php/core/apppassword"] = [(200, "{}")]
        let session = try await login.start(address())

        await #expect(throws: status == nil ? SyncProblem.offline : .server) { try await self.login.waitForAccount(session) }

        #expect(requests.last?.httpMethod == "DELETE")
        #expect(requests.last?.value(forHTTPHeaderField: "Authorization") != nil)
    }

    @Test func signingOutIsOnlyForNextcloudAndNeverFails() async throws {
        let server = try address()
        await login.signOut(SyncAccount(folderUrl: server, name: "lea", password: "geheim"))
        #expect(requests.isEmpty)
        await login.signOut(SyncAccount(folderUrl: server, name: "lea", password: "geheim", nextcloudUrl: server))
        #expect(requests.map { $0.url?.path() } == ["/ocs/v2.php/core/apppassword"])
    }
}

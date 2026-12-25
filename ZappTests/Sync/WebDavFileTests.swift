import Foundation
import Testing
@testable import Zapp

@MainActor
struct WebDavFileTests {
    private let cloud = FakeCloud()
    private var file: WebDavFile { WebDavFile(client: FakeServer.client, account: cloud.account) }

    @Test func theFirstFileCreatesTheFolderAndNeverReplacesAnother() async throws {
        #expect(try await file.read() == nil)
        _ = try await file.write(Data("eins".utf8), replacing: nil)

        #expect(cloud.requests.map(\.httpMethod) == ["GET", "PUT", "MKCOL", "PUT"])
        #expect(cloud.requests.last?.url?.path(percentEncoded: true) == "/remote.php/dav/files/lea/Zapp%20Next/zapp-next-sync.json")
        await #expect(throws: ChangedMeanwhile.self) { try await file.write(Data("zwei".utf8), replacing: nil) }
        #expect(cloud.text == "eins")
    }

    @Test func onlyTheVersionThatWasReadIsReplaced() async throws {
        cloud.put("eins")
        let read = try #require(try await file.read())
        #expect(read.data == Data("eins".utf8))
        #expect(try await file.read(knownVersion: read.version)?.data == nil)
        #expect(try await file.write(Data("zwei".utf8), replacing: read.version) == "\"2\"")
        #expect(try await file.read(knownVersion: read.version)?.data == Data("zwei".utf8))

        await #expect(throws: ChangedMeanwhile.self) { try await file.write(Data("drei".utf8), replacing: read.version) }
        #expect(cloud.text == "zwei")
        // A packed answer could have another version
        #expect(cloud.requests.filter { $0.httpMethod == "GET" }.allSatisfy { $0.value(forHTTPHeaderField: "Accept-Encoding") == "identity" })
    }

    @Test(arguments: [
        (401, SyncProblem.signIn), (302, .address), (423, .busy), (507, .full), (413, .tooLarge), (500, .server)
    ])
    func everyRefusalHasAName(status: Int, problem: SyncProblem) async throws {
        cloud.nextStatuses = [status, status]
        await #expect(throws: problem) { try await file.read() }
        await #expect(throws: problem) { try await file.write(Data(), replacing: "\"1\"") }
        // Nobody follows to another address, that would be one more request
        #expect(cloud.requests.count == 2)
    }

    @Test func withoutAPlaceForTheFolderTheAddressIsWrong() async throws {
        cloud.nextStatuses = [404, 409]
        await #expect(throws: SyncProblem.address) { try await file.write(Data(), replacing: nil) }
    }

    @Test func withoutAVersionNothingIsRead() async throws {
        cloud.put("eins")
        cloud.sendsVersion = false
        await #expect(throws: SyncProblem.noVersions) { try await file.read() }
    }

    @Test func aVeryLargeFileIsNeitherReadNorWritten() async throws {
        let largest = String(repeating: "x", count: SyncClient.maximumBytes)
        cloud.put(largest)
        #expect(try await file.read()?.data?.count == SyncClient.maximumBytes)

        cloud.put(largest + "x")
        await #expect(throws: SyncProblem.tooLarge) { try await file.read() }
        await #expect(throws: SyncProblem.tooLarge) { try await file.write(Data((largest + "x").utf8), replacing: "\"2\"") }
    }

    @Test func redirectsAndUnsafeAddressesNeverGetThePassword() async throws {
        let address = try #require(URL(string: "https://example.org/other"))
        let response = try #require(HTTPURLResponse(url: address, statusCode: 302, httpVersion: nil, headerFields: nil))
        let refusal = RedirectRefusal()
        // Otherwise the system would never ask it
        #expect(refusal.responds(to: #selector(
            URLSessionTaskDelegate.urlSession(_:task:willPerformHTTPRedirection:newRequest:completionHandler:)
        )))
        let followed = await withCheckedContinuation { continuation in
            refusal.urlSession(
                .shared, task: URLSession.shared.dataTask(with: address), willPerformHTTPRedirection: response,
                newRequest: URLRequest(url: address)
            ) { continuation.resume(returning: $0) }
        }
        #expect(followed == nil)

        var account = cloud.account
        let unsafe = try #require(URL(string: account.folderUrl.absoluteString.replacing("https:", with: "http:")))
        account = SyncAccount(folderUrl: unsafe, name: account.name, password: account.password)
        await #expect(throws: SyncProblem.address) { try await WebDavFile(client: FakeServer.client, account: account).read() }
        #expect(cloud.requests.isEmpty)
    }

    @Test func aBrokenCertificateIsNotTheSameAsNoConnection() {
        #expect(SyncProblem(URLError(.serverCertificateUntrusted) as any Error) == .certificate)
        #expect(SyncProblem(URLError(.timedOut) as any Error) == .offline)
        #expect(SyncProblem(URLError(.notConnectedToInternet) as any Error) == .offline)
    }
}

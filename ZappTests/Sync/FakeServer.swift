import Foundation
import Synchronization
@testable import Zapp

/// Answers all requests of a `SyncClient` instead of the network. Every test has a host of its own.
final class FakeServer: URLProtocol, @unchecked Sendable {
    struct Answer: Sendable {
        var status = 200
        var headers: [String: String] = [:]
        var body = Data()
    }

    typealias Handler = @Sendable (URLRequest) async throws -> Answer

    private static let handlers = Mutex<[String: Handler]>([:])

    static var client: SyncClient { SyncClient(protocols: [FakeServer.self]) }

    static func answer(_ host: String, with handler: @escaping Handler) {
        handlers.withLock { $0[host] = handler }
    }

    static func answer(to request: URLRequest) async throws -> Answer {
        let host = request.url?.host() ?? ""
        guard let handler = handlers.withLock({ $0[host] }) else { throw URLError(.cannotFindHost) }
        return try await handler(request)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        var request = request
        // The system hands the body over as a stream
        if let stream = request.httpBodyStream { request.httpBody = Self.read(stream) }
        Task { [request] in
            do {
                let answer = try await Self.answer(to: request)
                let response = HTTPURLResponse(
                    url: request.url!, statusCode: answer.status, httpVersion: "HTTP/1.1", headerFields: answer.headers
                )!
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: answer.body)
                client?.urlProtocolDidFinishLoading(self)
            } catch {
                client?.urlProtocol(self, didFailWithError: error)
            }
        }
    }

    private static func read(_ stream: InputStream) -> Data {
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 65536)
        while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 { data.append(contentsOf: buffer[..<count]) }
        return data
    }
}

/// WebDAV as in Nextcloud, but only in the memory. Keeps the folder and the file of the app.
@MainActor
final class FakeCloud {
    let account: SyncAccount
    private(set) var requests: [URLRequest] = []
    private(set) var text: String?
    var hasFolder = false
    var sendsVersion = true
    /// Status of the next answers, nil for the normal one.
    var nextStatuses: [Int?] = []
    /// Happens after the file was read and before it is written.
    var beforeWrite: () async -> Void = {}
    /// Goes up with every new file.
    private(set) var version = 0

    init() {
        let host = "\(UUID().uuidString.lowercased()).test"
        account = SyncAccount(
            folderUrl: URL(string: "https://\(host)/remote.php/dav/files/lea")!, name: "lea", password: "app-password"
        )
        FakeServer.answer(host) { [self] in await answer($0) }
    }

    func put(_ newText: String) {
        text = newText
        hasFolder = true
        version += 1
    }

    /// Changes the file like another device or a newer app.
    func replace(_ old: String, with new: String) {
        put((text ?? "").replacing(old, with: new))
    }

    func delete() {
        text = nil
    }

    func forgetRequests() {
        requests = []
    }

    private func answer(_ request: URLRequest) async -> FakeServer.Answer {
        requests.append(request)
        if request.httpMethod == "PUT" { await beforeWrite() }
        let next = nextStatuses.isEmpty ? nil : nextStatuses.removeFirst()
        let status = next ?? status(for: request)
        let isFile = [200, 204].contains(status)
        return FakeServer.Answer(
            status: status, headers: isFile && sendsVersion ? ["ETag": "\"\(version)\""] : [:],
            body: Data((request.httpMethod == "GET" && status == 200 ? text ?? "" : "").utf8)
        )
    }

    private func status(for request: URLRequest) -> Int {
        let password = Data("lea:app-password".utf8).base64EncodedString()
        guard request.value(forHTTPHeaderField: "Authorization") == "Basic \(password)" else { return 401 }
        switch request.httpMethod {
        case "GET":
            if text == nil { return 404 }
            return request.value(forHTTPHeaderField: "If-None-Match") == "\"\(version)\"" ? 304 : 200
        case "PUT":
            return write(request)
        case "MKCOL":
            defer { hasFolder = true }
            return hasFolder ? 405 : 201
        case "DELETE":
            defer { text = nil }
            return text == nil ? 404 : 204
        default:
            return 501
        }
    }

    private func write(_ request: URLRequest) -> Int {
        guard hasFolder else { return 409 }
        let expected = request.value(forHTTPHeaderField: "If-Match")
        let isNew = request.value(forHTTPHeaderField: "If-None-Match") == "*"
        guard text == nil ? isNew : expected == "\"\(version)\"" else { return 412 }
        put(String(decoding: request.httpBody ?? Data(), as: UTF8.self))
        return 204
    }
}

import Foundation
import Security

/// Why the devices are not the same now. The names are stored, so they must never change.
nonisolated enum SyncProblem: String, Codable, Error, CaseIterable {
    case offline, certificate, signIn, address, broken, newer, tooLarge, almostTooLarge
    /// The server does not say which version of the file it has sent.
    case noVersions
    case busy, full, tooManyProfiles
    /// The password could not be stored or read safely.
    case keyStore
    case server

    init(_ error: any Error) {
        self = switch error {
        case let problem as SyncProblem: problem
        case SyncFile.ReadError.newer: .newer
        case SyncFile.ReadError.broken: .broken
        case let error as URLError: SyncProblem(error)
        default: .server
        }
    }

    private init(_ error: URLError) {
        self = switch error.code {
        case .serverCertificateHasBadDate, .serverCertificateUntrusted, .serverCertificateHasUnknownRoot,
             .serverCertificateNotYetValid, .secureConnectionFailed, .clientCertificateRequired, .clientCertificateRejected:
            .certificate
        default: .offline
        }
    }

    /// Nil if the server has done what it was asked for.
    init?(status: Int) {
        switch status {
        case 200..<300: return nil
        case 401: self = .signIn
        case 300..<400, 404, 405, 409: self = .address
        case 413: self = .tooLarge
        case 423: self = .busy
        case 507: self = .full
        default: self = .server
        }
    }
}

/// Another device has written the file since it was read, or the profiles on this one have changed.
nonisolated struct ChangedMeanwhile: Error {}

/// Where the file is.
nonisolated struct SyncAccount: Equatable, Sendable {
    /// The folder on the server in which our own one is.
    let folderUrl: URL
    let name: String
    /// Is only sent to the host of the address.
    let password: String
    /// Nil for any other server.
    var nextcloudUrl: URL?

    func request(_ url: URL, method: String = "GET") -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("Basic " + Data("\(name):\(password)".utf8).base64EncodedString(), forHTTPHeaderField: "Authorization")
        return request
    }
}

/// Only talks to servers with a valid certificate and never follows to another address, which could be one that must not
/// know the password.
nonisolated struct SyncClient: Sendable {
    /// Has room for several years of history. The same in the Android app, otherwise one of them could not read what the
    /// other has written.
    static let maximumBytes = 10_000_000
    /// From here on the page asks the user to delete something.
    static let almostTooManyBytes = 8_000_000

    nonisolated struct Answer: Sendable {
        let status: Int
        let data: Data
        /// The ETag, names the version of a file.
        let version: String?

        /// Throws if the server has refused the request.
        func check() throws {
            if let problem = SyncProblem(status: status) { throw problem }
        }
    }

    private let session: URLSession

    /// - Parameter protocols: Answers instead of the network, for tests.
    init(protocols: [AnyClass]? = nil) {
        let configuration = URLSessionConfiguration.ephemeral
        if let protocols { configuration.protocolClasses = protocols }
        // With a cache the system would answer "nothing has changed" itself and show the old file
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.tlsMinimumSupportedProtocolVersion = .TLSv12
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 180
        session = URLSession(configuration: configuration, delegate: RedirectRefusal(), delegateQueue: nil)
    }

    @concurrent
    func send(_ request: URLRequest) async throws -> Answer {
        guard request.url?.scheme == "https" else { throw SyncProblem.address }
        do {
            let (bytes, response) = try await session.bytes(for: request)
            guard let response = response as? HTTPURLResponse else { throw SyncProblem.server }
            var data = Data()
            for try await byte in bytes {
                guard data.count < Self.maximumBytes else {
                    bytes.task.cancel()
                    throw SyncProblem.tooLarge
                }
                data.append(byte)
            }
            return Answer(status: response.statusCode, data: data, version: response.value(forHTTPHeaderField: "ETag"))
        } catch URLError.cancelled {
            throw CancellationError()
        }
    }
}

nonisolated final class RedirectRefusal: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

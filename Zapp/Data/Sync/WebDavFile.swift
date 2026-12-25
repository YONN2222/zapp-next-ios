import Foundation

/// The synced file on the server of the user.
nonisolated struct WebDavFile: Sendable {
    nonisolated struct Content: Sendable {
        /// Nil if the file is still the one with the known version.
        let data: Data?
        /// Needed to write the next one.
        let version: String
    }

    let client: SyncClient
    let account: SyncAccount

    private var folderUrl: URL { account.folderUrl.appending(path: "Zapp Next") }
    private var fileUrl: URL { folderUrl.appending(path: "zapp-next-sync.json") }

    /// Nil if there is no file yet.
    ///
    /// - Parameter knownVersion: Is not sent again if nothing has changed. Nil always loads the file.
    func read(knownVersion: String? = nil) async throws -> Content? {
        var request = account.request(fileUrl)
        // Packed answers have another version in front of some servers, which they do not know when writing
        request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
        request.setValue(knownVersion, forHTTPHeaderField: "If-None-Match")

        let answer = try await client.send(request)
        if answer.status == 404 { return nil }
        if answer.status == 304, let knownVersion { return Content(data: nil, version: knownVersion) }
        try answer.check()
        guard let version = answer.version else { throw SyncProblem.noVersions }
        return Content(data: answer.data, version: version)
    }

    /// Returns the version of the new file, nil if the server does not say it. Throws `ChangedMeanwhile` if there is
    /// another file now.
    ///
    /// - Parameter version: Of the file that was read, nil if there was none.
    func write(_ data: Data, replacing version: String?) async throws -> String? {
        guard data.count <= SyncClient.maximumBytes else { throw SyncProblem.tooLarge }
        var request = account.request(fileUrl, method: "PUT")
        request.httpBody = data
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let version {
            request.setValue(version, forHTTPHeaderField: "If-Match")
        } else {
            request.setValue("*", forHTTPHeaderField: "If-None-Match")
        }

        if let answer = try await put(request) { return answer.version }
        try await createFolder()
        guard let answer = try await put(request) else { throw SyncProblem.address }
        return answer.version
    }

    func delete() async throws {
        let answer = try await client.send(account.request(fileUrl, method: "DELETE"))
        if answer.status != 404 { try answer.check() }
    }

    /// Nil if there is no folder.
    private func put(_ request: URLRequest) async throws -> SyncClient.Answer? {
        let answer = try await client.send(request)
        switch answer.status {
        case 412: throw ChangedMeanwhile()
        case 404, 409: return nil
        default:
            try answer.check()
            return answer
        }
    }

    private func createFolder() async throws {
        let answer = try await client.send(account.request(folderUrl, method: "MKCOL"))
        // 405: another device was faster
        if answer.status != 405 { try answer.check() }
    }
}

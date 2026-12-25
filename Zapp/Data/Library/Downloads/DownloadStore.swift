import Combine
import Foundation

/// The downloads of all profiles. A file exists only once on the device, its owners are the profiles that loaded it.
@MainActor
final class DownloadStore: ObservableObject {
    static let shared = DownloadStore(defaults: .standard)

    @Published private(set) var downloads: [PersistedMediathekShow]

    private let defaults: UserDefaults
    private let key = "downloads"

    init(defaults: UserDefaults) {
        self.defaults = defaults
        downloads = defaults.loadJSON(forKey: key) ?? []
    }

    func download(_ apiId: String) -> PersistedMediathekShow? {
        downloads.first { $0.apiId == apiId }
    }

    func saveDownloads(_ downloads: [PersistedMediathekShow]) {
        self.downloads = downloads
        defaults.saveJSON(downloads, forKey: key)
    }

    /// Changes one entry at once. Never keep a loaded list across an `await`, the user can change it meanwhile.
    /// Returns false if the download has been deleted.
    @discardableResult
    func update(_ apiId: String, change: (inout PersistedMediathekShow) -> Void) -> Bool {
        var downloads = downloads
        guard let index = downloads.firstIndex(where: { $0.apiId == apiId }) else { return false }
        change(&downloads[index])
        downloads[index].updatedAt = Date()
        saveDownloads(downloads)
        return true
    }

    func addOwner(_ profileId: String, to apiId: String) {
        update(apiId) { $0.owners = ($0.owners ?? []).union([profileId]) }
    }

    func removeOwner(_ profileId: String, from apiId: String) {
        update(apiId) { $0.owners?.remove(profileId) }
    }

    /// For the downloads of the builds up to 1.0.0 (23), which had no profiles. Cancelled ones stayed in their list.
    func adoptOldDownloads(for profileId: String) {
        var downloads = downloads.filter { $0.downloadStatus != .none }
        for index in downloads.indices { downloads[index].owners = [profileId] }
        saveDownloads(downloads)
    }
}

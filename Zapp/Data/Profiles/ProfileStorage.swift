import Foundation
import OSLog

/// The place for everything that belongs to one profile: its own defaults for settings and its own folder for lists.
struct ProfileStorage {
    let defaults: UserDefaults
    let folder: URL
    let suite: String
    var lists: FolderStorage { FolderStorage(folder: folder) }

    init(profileId: String) {
        suite = "com.yonn2222.Zapp.profile.\(profileId)"
        // Only the id of the app itself is not allowed as a name
        defaults = UserDefaults(suiteName: suite)!
        folder = URL.applicationSupportDirectory.appending(path: "Profiles/\(profileId)")
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            // What somebody has watched does not go into the backup in the cloud
            try folder.excludeFromBackup()
        } catch {
            let logger = Logger(subsystem: "com.yonn2222.Zapp", category: "ProfileStorage")
            logger.error("Could not create the folder of a profile: \(String(describing: error))")
        }
    }

    func delete() {
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: folder)
    }

    /// Moves what the builds up to 1.0.0 (23) stored, they had no profiles. Each value is only removed after it was copied.
    @MainActor
    func adoptOldData(from device: UserDefaults, oldFolder: URL) {
        let startedKey = "continueWatching", bookmarksKey = "bookmarks"
        if let started: [PersistedMediathekShow] = device.loadJSON(forKey: startedKey) {
            lists.saveJSON(started, forKey: startedKey)
            if lists.hasFile(startedKey) { device.removeObject(forKey: startedKey) }
        }
        if let bookmarks: [PersistedMediathekShow] = device.loadJSON(forKey: bookmarksKey) {
            // The last one was added last
            SavedItemStore(storage: lists).add(bookmarks.reversed().map { SavedTitle(content: .show($0.show), savedAt: $0.createdAt) })
            if bookmarks.isEmpty || lists.hasFile(SavedItemStore.key) { device.removeObject(forKey: bookmarksKey) }
        }

        let orderKey = "channelOrdering.order", namesKey = "channelOrdering.customNames"
        let settings = AppSettings(device: device, profile: defaults)
        if let order = device.stringArray(forKey: orderKey) {
            settings.liveChannels = Arrangement(rawValue: order.map { "+" + $0 }.joined(separator: "\n"))
            device.removeObject(forKey: orderKey)
        }
        if let names = device.dictionary(forKey: namesKey) as? [String: String] {
            settings.liveNames = TextTable(names)
            device.removeObject(forKey: namesKey)
        }

        let searchFolder = oldFolder.appending(path: "SearchHistory")
        if let data = try? Data(contentsOf: searchFolder.appending(path: "history.json")),
           let searches = try? JSONDecoder().decode([String].self, from: data) {
            lists.saveJSON(searches, forKey: "mediathekSearchHistory")
            try? FileManager.default.removeItem(at: searchFolder)
        }
    }
}

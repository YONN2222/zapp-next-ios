import Combine
import Foundation

/// Everything about the sync that belongs to this device. It is neither in our backup file nor in the backup of the system:
/// another device is another device and does not have the password.
@MainActor
final class SyncState: ObservableObject {
    static let shared = SyncState(storage: FolderStorage.sync)

    private static let firstWait: TimeInterval = 15 * 60
    private static let longestWait: TimeInterval = 24 * 3600

    /// How to reach the file. The password is in the keychain.
    struct Account: Codable, Equatable {
        let folderUrl: URL
        let name: String
        /// Nil for any other server.
        let nextcloudUrl: URL?
    }

    /// The file that is completely on this device.
    struct SeenVersion: Codable {
        let file: String
        /// Did not stop the sync and is still there as long as nothing changes.
        let problem: SyncProblem?
        let app: String
    }

    struct Failures: Codable {
        /// In a row.
        let count: Int
        let lastAt: Date
        let app: String
    }

    /// New fields have to be optional, otherwise an update of the app forgets the connection.
    private struct Stored: Codable {
        /// Says nothing about the device, but is always the same.
        var deviceId = String(UUID().uuidString.lowercased().prefix(8))
        /// Nil as long as nothing is connected.
        var account: Account?
        /// Ids of the profiles on this device to their ids in the file.
        var links: [String: String] = [:]
        /// Ids of profiles that stay on this device.
        var onlyHere: Set<String> = []
        /// Ids of profiles that were only here and have not been synced again yet.
        var comingBack: Set<String> = []
        /// By the id in the file. Kept for ever, so a new file does not bring any of them back.
        var deletedProfiles: [String: EntryChange] = [:]
        var lastSyncAt: Date?
        /// Version of the app that was the last one to sync.
        var lastApp: String?
        var seenVersion: SeenVersion?
        /// Of the last try, nil if it went well.
        var problem: SyncProblem?
        /// In a row.
        var refusedSignIns = 0
        var failures: Failures?
    }

    @Published private var stored: Stored {
        didSet { storage.saveJSON(stored, forKey: key) }
    }
    /// True while a sync is running.
    @Published var isRunning = false

    private let storage: any ListStorage
    private let key = "sync"
    /// A newer app can understand more of the file and can have solved a problem.
    private let appVersion: String

    init(storage: any ListStorage, appVersion: String = Bundle.main.versionAndBuild) {
        self.storage = storage
        self.appVersion = appVersion
        let known: Stored? = storage.loadJSON(forKey: key)
        stored = known ?? Stored()
        // The id has to stay the same from now on
        if known == nil { storage.saveJSON(stored, forKey: key) }
    }

    var deviceId: String { stored.deviceId }
    var account: Account? { stored.account }
    var links: [String: String] { stored.links }
    var onlyHere: Set<String> { stored.onlyHere }
    var comingBack: Set<String> { stored.comingBack }
    var deletedProfiles: [String: EntryChange] { stored.deletedProfiles }
    var lastSyncAt: Date? { stored.lastSyncAt }
    var problem: SyncProblem? { stored.problem }
    var refusedSignIns: Int { stored.refusedSignIns }

    /// Nil if the file has to be read again.
    var seenVersion: SeenVersion? { stored.seenVersion.flatMap { $0.app == appVersion ? $0 : nil } }

    /// Everything in the file has to be read once more.
    var isUpdated: Bool { stored.lastApp != nil && stored.lastApp != appVersion }

    // MARK: Connection

    func connect(_ account: Account) {
        stored.account = account
    }

    /// What stays on this device stays there, also with the next account.
    func forgetAccount() {
        var empty = Stored()
        empty.deviceId = stored.deviceId
        empty.onlyHere = stored.onlyHere
        stored = empty
    }

    // MARK: Profiles

    func setLinks(_ links: [String: String]) {
        if links != stored.links { stored.links = links }
    }

    func forgetLink(_ profileId: String) {
        stored.links[profileId] = nil
    }

    /// The profile is also on other devices or will be.
    func isSynced(_ profileId: String) -> Bool {
        account != nil && links[profileId] != nil && !onlyHere.contains(profileId)
    }

    /// One that is synced again may have missed something.
    func setOnlyHere(_ profileIds: Set<String>) {
        var changed = stored
        changed.comingBack = comingBack.union(onlyHere.subtracting(profileIds)).subtracting(profileIds)
        changed.onlyHere = profileIds
        changed.seenVersion = nil
        stored = changed
    }

    func setSynced(_ profileId: String, _ isSynced: Bool) {
        setOnlyHere(isSynced ? onlyHere.subtracting([profileId]) : onlyHere.union([profileId]))
    }

    func forgetComingBack(_ profileIds: some Sequence<String>) {
        stored.comingBack.subtract(profileIds)
    }

    /// The user deletes a profile.
    func noteDeletedProfile(_ profileId: String) {
        var changed = stored
        if isSynced(profileId), let fileId = links[profileId] {
            changed.deletedProfiles[fileId] = EntryChange(changedAt: 0).next(isDeleted: true)
        }
        changed.links[profileId] = nil
        changed.onlyHere.remove(profileId)
        changed.comingBack.remove(profileId)
        // There can be room for another one now
        changed.seenVersion = nil
        stored = changed
    }

    /// Remembers what is deleted in the file.
    func noteDeletions(in file: SyncFile) {
        let deletions = file.profiles.filter(\.value.isDeleted).compactMapValues(\.profileEntry?.change)
        stored.deletedProfiles.merge(deletions) { $1 }
    }

    // MARK: Runs

    func noteSuccess(_ problem: SyncProblem?, at now: Date) {
        var changed = stored
        changed.problem = problem
        changed.failures = nil
        changed.refusedSignIns = 0
        changed.lastSyncAt = now
        stored = changed
    }

    func noteFailure(_ problem: SyncProblem, at now: Date) {
        var changed = stored
        changed.problem = problem
        changed.failures = Failures(count: (currentFailures?.count ?? 0) + 1, lastAt: now, app: appVersion)
        if problem == .signIn { changed.refusedSignIns += 1 }
        stored = changed
    }

    func forgetFailures() {
        stored.failures = nil
        stored.refusedSignIns = 0
    }

    /// - Parameter version: Of the file that is completely on this device now, nil if the server does not say it.
    func noteSeen(_ version: String?, problem: SyncProblem?) {
        stored.seenVersion = version.map { SeenVersion(file: $0, problem: problem, app: appVersion) }
        stored.lastApp = appVersion
    }

    /// The sync by itself waits longer after every failure.
    func isWaiting(at now: Date) -> Bool {
        guard let failures = currentFailures else { return false }
        let wait = min(Self.firstWait * pow(2, Double(min(failures.count - 1, 10))), Self.longestWait)
        // Below 0 the clock was wrong before
        return (0..<wait).contains(now.timeIntervalSince(failures.lastAt))
    }

    private var currentFailures: Failures? { stored.failures.flatMap { $0.app == appVersion ? $0 : nil } }
}

private extension FolderStorage {
    static var sync: FolderStorage {
        let folder = URL.applicationSupportDirectory.appending(path: "Sync")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? folder.excludeFromBackup()
        return FolderStorage(folder: folder)
    }
}

nonisolated extension Bundle {
    /// Another text after every update.
    var versionAndBuild: String {
        ["CFBundleShortVersionString", "CFBundleVersion"]
            .map { object(forInfoDictionaryKey: $0) as? String ?? "" }
            .joined(separator: " ")
    }
}

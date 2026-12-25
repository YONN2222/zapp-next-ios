import Foundation
import OSLog

/// What the user sees before the first sync.
struct FirstTime {
    let file: SyncFile
    let localProfiles: [LocalProfile]
    /// Profiles on this device that are already in the file, see `SyncLinks.find`.
    let links: [String: String]
    /// Ids in the file, see `SyncLinks.choices`.
    let choices: [String]
    /// Ids of profiles that already stay on this device.
    let onlyHere: Set<String>
}

/// Keeps the profiles of all devices of the user the same, with one file on a server of the user.
@MainActor
final class SyncRepository {
    static let shared = SyncRepository(
        profiles: .shared, state: .shared, client: SyncClient(), password: .keychain("syncPassword")
    )

    private static let maximumTries = 3
    /// After this many it waits for the user, otherwise the server could lock the account.
    private static let maximumRefusedSignIns = 3
    private static let logger = Logger(subsystem: "com.yonn2222.Zapp", category: "Sync")

    let state: SyncState
    let login: NextcloudLogin
    private let profiles: ProfileStore
    private let client: SyncClient
    private let password: SecretStorage
    private let now: () -> Date
    private let run: SyncRun
    private var isBusy = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    init(
        profiles: ProfileStore, state: SyncState, client: SyncClient, password: SecretStorage, now: @escaping () -> Date = { Date() }
    ) {
        self.profiles = profiles
        self.state = state
        self.client = client
        self.password = password
        self.now = now
        login = NextcloudLogin(client: client)
        run = SyncRun(profiles: profiles, state: state)
    }

    // MARK: Connection

    func findProfiles(_ account: SyncAccount) async throws -> FirstTime {
        let isKnown = isConnected(to: account)
        let deletedHere = isKnown ? Set(state.deletedProfiles.keys) : []
        var file = try await SyncRun.file(in: WebDavFile(client: client, account: account).read())
        file.profiles = file.profiles.filter { !deletedHere.contains($0.key) }
        var localProfiles: [LocalProfile] = []
        for profile in profiles.profiles { localProfiles.append(run.describe(profile, try await run.snapshot(of: profile))) }
        // New ones do not need an id yet
        let links = SyncLinks.find(
            for: localProfiles, known: isKnown ? state.links : [:], onlyHere: Set(localProfiles.map(\.id)),
            deletedHere: deletedHere, in: file
        ) { "" }.filter { file.profiles[$0.value] != nil }

        let openId = profiles.session.profileId
        let openProfile = localProfiles.first { $0.id == openId && !state.onlyHere.contains(openId) }
        let choices = openProfile.map { SyncLinks.choices(for: $0, links: links, in: file) } ?? []
        // The open one becomes the chosen one, and an unused one disappears
        let shownProfiles = localProfiles.filter { $0.id == openId ? choices.isEmpty : !$0.isUnused }
        return FirstTime(file: file, localProfiles: shownProfiles, links: links, choices: choices, onlyHere: state.onlyHere)
    }

    /// The address can be typed in another way, and two users can have the same one. With Nextcloud the address names the
    /// user, who can sign in with different names.
    private func isConnected(to account: SyncAccount) -> Bool {
        guard let known = state.account, known.folderUrl.comparableAddress == account.folderUrl.comparableAddress else { return false }
        return known.name == account.name || known.nextcloudUrl != nil || account.nextcloudUrl != nil
    }

    /// Signing in again to the same folder goes on where it stopped.
    ///
    /// - Parameters:
    ///   - onlyHere: Ids of profiles that stay on this device.
    ///   - chosenId: Of the profile in the file that the open one becomes.
    func connect(_ account: SyncAccount, onlyHere: Set<String>, chosenId: String? = nil, in file: SyncFile = SyncFile()) async throws {
        try await exclusively {
            guard password.save(Data(account.password.utf8)) else { throw SyncProblem.keyStore }
            if !isConnected(to: account) {
                state.forgetAccount()
                forgetDeletions()
            }
            state.setOnlyHere(onlyHere)
            state.forgetFailures()
            if let chosenId, let entry = file.profiles[chosenId]?.profileEntry {
                let openProfile = profiles.active
                state.setLinks(state.links.merging([openProfile.id: chosenId]) { $1 })
                SyncedProfiles(profiles: profiles, state: state).takeOver(entry, for: openProfile)
            }
            state.connect(SyncState.Account(folderUrl: account.folderUrl, name: account.name, nextcloudUrl: account.nextcloudUrl))
        }
    }

    /// Throws if the file could not be deleted, then nothing has changed.
    func disconnect(deletesFile: Bool) async throws {
        try await exclusively {
            guard let stored = state.account else { return }
            do {
                let account = try open(stored)
                if deletesFile { try await WebDavFile(client: client, account: account).delete() }
                await login.signOut(account)
            } catch SyncProblem.keyStore where !deletesFile {
                // A password that can not be read any more must not stop anybody from disconnecting
            }
            password.delete()
            state.forgetAccount()
            forgetDeletions()
        }
    }

    /// Without a connection nobody needs to know what was deleted. The keychain survives when the app is deleted.
    func cleanUpIfNotConnected() {
        guard state.account == nil else { return }
        password.delete()
        forgetDeletions()
    }

    private func forgetDeletions() {
        for profile in profiles.profiles {
            profiles.session(of: profile).changes.values.forEach { $0.forgetDeletions() }
        }
    }

    private func open(_ account: SyncState.Account) throws -> SyncAccount {
        guard let data = password.load() else { throw SyncProblem.keyStore }
        return SyncAccount(
            folderUrl: account.folderUrl, name: account.name, password: String(decoding: data, as: UTF8.self),
            nextcloudUrl: account.nextcloudUrl
        )
    }

    // MARK: Sync

    func hasNewChanges() async -> Bool {
        guard state.account != nil else { return false }
        return await run.hasNewChanges()
    }

    /// Never fails, the state tells how it went. Waits for a run that has already started.
    ///
    /// - Parameter isAskedByUser: Otherwise it waits longer after every failure and gives up after several refused sign-ins.
    func sync(isAskedByUser: Bool) async {
        await exclusively {
            let mayTry = isAskedByUser || (state.refusedSignIns < Self.maximumRefusedSignIns && !state.isWaiting(at: now()))
            guard let account = state.account, mayTry else { return }

            state.isRunning = true
            defer { state.isRunning = false }
            do {
                let problem = try await syncUntilWritten(WebDavFile(client: client, account: try open(account)))
                state.noteSuccess(problem, at: now())
            } catch is CancellationError {
                // The system has ended the app's time in the background, the next run does it
            } catch {
                let problem = SyncProblem(error)
                // Without the error, its text can contain the address
                Self.logger.error("Could not sync: \(problem.rawValue)")
                state.noteFailure(problem, at: now())
            }
        }
    }

    /// Returns a problem that did not stop it.
    private func syncUntilWritten(_ remoteFile: WebDavFile) async throws -> SyncProblem? {
        for _ in 0..<Self.maximumTries {
            do {
                return try await run.once(remoteFile)
            } catch is ChangedMeanwhile {
                // Another device was faster, so its file has to be merged first
            }
        }
        throw SyncProblem.busy
    }

    /// Only one thing at a time, the others wait.
    private func exclusively(_ action: () async throws -> Void) async rethrows {
        while isBusy { await withCheckedContinuation { waiting.append($0) } }
        isBusy = true
        defer {
            isBusy = false
            if !waiting.isEmpty { waiting.removeFirst().resume() }
        }
        try await action()
    }
}

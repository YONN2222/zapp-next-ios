import Combine
import Foundation

enum SyncPanel {
    case nextcloudForm, webDavForm, connecting
    /// Waits until the user has signed in on this page.
    case signIn(URL)
    /// Nothing has been changed yet.
    case profiles(SyncAccount, FirstTime)
    case disconnect
    case failure(SyncProblem)
}

/// Leads through connecting and disconnecting on the page "Sicherung".
@MainActor
final class SyncModel: ObservableObject {
    /// Stays while the panel disappears.
    @Published private(set) var panel = SyncPanel.connecting
    @Published var isPanelOpen = false {
        didSet { if oldValue && !isPanelOpen { stop() } }
    }

    // What the user enters is here and not in the views, because the panel can replace them while it changes its height

    @Published var address = ""
    @Published var name = ""
    @Published var password = ""
    @Published var showsLoginPage = false
    /// Ids of profiles that will stay on this device.
    @Published var onlyHere: Set<String> = []
    /// Id in the file of the profile that the open one becomes, nil if there is no choice.
    @Published var chosenId: String?

    private let repository: SyncRepository
    private var connecting: Task<Void, Never>?

    init(repository: SyncRepository? = nil) {
        self.repository = repository ?? .shared
    }

    func open(_ panel: SyncPanel) {
        self.panel = panel
        isPanelOpen = true
    }

    func connectNextcloud() {
        attempt { [self] in
            guard let url = URL.cloud(address) else { throw SyncProblem.address }
            let session = try await repository.login.start(url)
            try Task.checkCancellation()
            panel = .signIn(session.loginUrl)

            if let account = try await repository.login.waitForAccount(session) {
                try await findProfiles(account)
            } else {
                isPanelOpen = false
            }
        }
    }

    func connectWebDav() {
        attempt { [self] in
            guard let url = URL.cloud(address) else { throw SyncProblem.address }
            let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
            try await findProfiles(SyncAccount(folderUrl: url, name: name, password: password))
        }
    }

    private func findProfiles(_ account: SyncAccount) async throws {
        do {
            try Task.checkCancellation()
            showsLoginPage = false
            panel = .connecting
            let firstTime = try await repository.findProfiles(account)
            try Task.checkCancellation()
            onlyHere = firstTime.onlyHere
            chosenId = firstTime.choices.first
            panel = .profiles(account, firstTime)
        } catch {
            forgetPassword(of: account)
            throw error
        }
    }

    /// From now on the password is used, so closing the panel must not make it useless any more.
    func confirm(_ account: SyncAccount, _ firstTime: FirstTime) {
        attempt { [self] in
            do {
                try await repository.connect(account, onlyHere: onlyHere, chosenId: chosenId, in: firstTime.file)
            } catch {
                forgetPassword(of: account)
                throw error
            }
            isPanelOpen = false
            syncNow()
        }
    }

    func disconnect(deletesFile: Bool) {
        attempt { [self] in
            try await repository.disconnect(deletesFile: deletesFile)
            isPanelOpen = false
        }
    }

    /// Goes on after the page was closed.
    func syncNow() {
        Task { [repository] in await repository.sync(isAskedByUser: true) }
    }

    func setSynced(_ profileId: String, _ isSynced: Bool) {
        repository.state.setSynced(profileId, isSynced)
        if isSynced { syncNow() }
    }

    private func attempt(_ action: @escaping () async throws -> Void) {
        connecting?.cancel()
        panel = .connecting
        connecting = Task {
            do {
                try await action()
            } catch {
                // The user has closed the panel
                if !Task.isCancelled { panel = .failure(SyncProblem(error)) }
            }
        }
    }

    private func stop() {
        connecting?.cancel()
        password = ""
        if case .profiles(let account, _) = panel { forgetPassword(of: account) }
    }

    /// Nobody uses the new one, so the server should not know it any more either.
    private func forgetPassword(of account: SyncAccount) {
        Task { [repository] in await repository.login.signOut(account) }
    }
}

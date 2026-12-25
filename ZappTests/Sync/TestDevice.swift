import Foundation
@testable import Zapp

/// The app of one user, several of them can live in the same test.
@MainActor
final class TestDevice {
    let profiles: ProfileStore
    private(set) var state: SyncState
    private(set) var repository: SyncRepository
    /// Of the sync itself, changes always use the one of the computer.
    var now = Date()

    private let cloud: FakeCloud
    private let defaults = UserDefaults(suiteName: UUID().uuidString)!
    private let password = SecretStorage.inMemory()

    init(_ cloud: FakeCloud) {
        self.cloud = cloud
        profiles = ProfileStore(
            device: defaults, downloads: DownloadStore(defaults: defaults), firstId: UUID().uuidString,
            oldFolder: URL.temporaryDirectory.appending(path: UUID().uuidString), kidsPin: .inMemory()
        )
        state = SyncState(storage: defaults, appVersion: "1")
        repository = SyncRepository(profiles: profiles, state: state, client: FakeServer.client, password: password)
        restart(appVersion: "1")
    }

    /// The next start of the app.
    func restart(appVersion: String) {
        let state = SyncState(storage: defaults, appVersion: appVersion)
        self.state = state
        repository = SyncRepository(
            profiles: profiles, state: state, client: FakeServer.client, password: password, now: { [unowned self] in now }
        )
        profiles.onDelete = { state.noteDeletedProfile($0) }
    }

    func cleanUp() {
        profiles.profiles.forEach { ProfileStorage(profileId: $0.id).delete() }
    }

    var session: ProfileSession { profiles.session }
    var first: Profile { profiles.profiles[0] }
    var last: Profile { profiles.profiles[profiles.profiles.count - 1] }
    var names: [String] { profiles.profiles.map(\.name) }
    var savedIds: [String] { session.savedItems.titles.map(\.id) }

    @discardableResult
    func connect(onlyHere: Set<String> = []) async throws -> TestDevice {
        try await repository.connect(cloud.account, onlyHere: onlyHere)
        return self
    }

    @discardableResult
    func sync() async -> SyncProblem? {
        await waitForTheNextMillisecond()
        await repository.sync(isAskedByUser: true)
        return state.problem
    }

    func syncByItself() async {
        await repository.sync(isAskedByUser: false)
    }

    /// The changes of two devices are never made at the same time.
    private func waitForTheNextMillisecond() async {
        try? await Task.sleep(for: .milliseconds(3))
    }

    func toggle(_ id: String) async {
        await waitForTheNextMillisecond()
        session.savedItems.toggle(series(id))
    }

    func watch(_ id: String, position: Double) async {
        await waitForTheNextMillisecond()
        session.library.savePlaybackPosition(show: TestShow.make(id: id), position: position, duration: 1000)
    }

    var positions: [String: Double] {
        session.library.startedShows.keyed(by: \.apiId).mapValues(\.playbackPosition)
    }

    /// With a title, so the profile is not empty.
    func createProfile(_ name: String, picture: String, saved id: String, isKids: Bool = false) async -> Profile {
        await waitForTheNextMillisecond()
        let profile = profiles.create(name: name, picture: picture, isKids: isKids)!
        profiles.session(of: profile).savedItems.toggle(series(id))
        return profile
    }

    /// Everything that is synced, by the name of the profile.
    func content() async throws -> [String: SyncProfile] {
        var content: [String: SyncProfile] = [:]
        for profile in profiles.profiles {
            let snapshot = try await profiles.session(of: profile).snapshot(of: profile, deviceId: state.deviceId)
            content[profile.name] = snapshot.lists.filter { !$0.value.isEmpty }
        }
        return content
    }
}

func series(_ id: String) -> CatalogItem {
    CatalogItem(id: id, source: .ard, kind: .series, title: id)
}

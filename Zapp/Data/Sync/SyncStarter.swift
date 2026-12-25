import Combine
import UIKit

/// Decides when the sync starts by itself. It never asks the server again and again.
final class SyncStarter {
    static let shared = SyncStarter()
    private static let pauseAtTheStart: TimeInterval = 15 * 60

    private let repository = SyncRepository.shared
    private var subscriptions = Set<AnyCancellable>()

    /// Called once when the app starts.
    func start() {
        repository.cleanUpIfNotConnected()
        NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)
            .sink { [weak self] _ in self?.onOpened() }
            .store(in: &subscriptions)
        NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)
            .sink { [weak self] _ in self?.onLeft() }
            .store(in: &subscriptions)
    }

    static func isOld(_ lastSyncAt: Date?, now: Date = Date()) -> Bool {
        guard let lastSyncAt else { return true }
        // A time in the future comes from a wrong clock
        return !(0...pauseAtTheStart).contains(now.timeIntervalSince(lastSyncAt))
    }

    private func onOpened() {
        guard repository.state.account != nil, Self.isOld(repository.state.lastSyncAt) else { return }
        run { true }
    }

    /// Call this when the player or the app was left.
    func onLeft() {
        guard repository.state.account != nil else { return }
        run { [repository] in await repository.hasNewChanges() }
    }

    private func run(ifNeeded isNeeded: @escaping () async -> Bool) {
        // The system gives an app that is being left some more seconds
        let time = BackgroundTime()
        let task = Task {
            // Later than everybody who still has to save something, like the player
            if await isNeeded() { await repository.sync(isAskedByUser: false) }
            time.end()
        }
        time.begin { task.cancel() }
    }
}

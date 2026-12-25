import UIKit

/// Asks the system for the seconds it gives an app that is being left.
@MainActor
final class BackgroundTime {
    private var id = UIBackgroundTaskIdentifier.invalid

    func begin(onExpiry: @escaping @MainActor @Sendable () async -> Void = {}) {
        guard id == .invalid else { return }
        id = UIApplication.shared.beginBackgroundTask { [weak self] in
            Task { @MainActor in
                await onExpiry()
                self?.end()
            }
        }
    }

    func end() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}

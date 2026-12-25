import Foundation
import OSLog
import UIKit
import UserNotifications

/// The only place that talks to the notifications of the system. Without permission nothing is planned,
/// everything else in the app keeps working.
final class LocalNotifications {
    static let shared = LocalNotifications()

    private let center = UNUserNotificationCenter.current()
    private let logger = Logger(subsystem: "com.yonn2222.Zapp", category: "LocalNotifications")

    /// `asking` shows the question of the system, but only once in the life of the app.
    func isAllowed(asking: Bool = false) async -> Bool {
        let status = await center.notificationSettings().authorizationStatus
        if status == .notDetermined, asking {
            return (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        }
        return [.authorized, .provisional, .ephemeral].contains(status)
    }

    /// The user has said no, only the system settings can change that.
    func isRefused() async -> Bool {
        await center.notificationSettings().authorizationStatus == .denied
    }

    func add(_ requests: [UNNotificationRequest]) async {
        for request in requests {
            do {
                try await center.add(request)
            } catch {
                logger.error("Could not plan a notification: \(String(describing: error))")
            }
        }
    }

    func remove(_ identifiers: [String]) {
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        center.removeDeliveredNotifications(withIdentifiers: identifiers)
    }

    /// Replaces everything pending of these kinds, and forgets profiles that do not exist any more.
    func replace(_ kinds: [PlannedNotification.Kind], with requests: [UNNotificationRequest], profileIds: [String]) async {
        let pending = await center.pendingNotificationRequests().map(\.identifier)
        let outdated = pending.filter { identifier in
            let parts = identifier.split(separator: "/", maxSplits: 2).map(String.init)
            guard parts.count == 3 else { return false }
            return kinds.contains { $0.rawValue == parts[0] } || !profileIds.contains(parts[1])
        }
        center.removePendingNotificationRequests(withIdentifiers: outdated)
        await add(requests)
    }

    /// Opens what was tapped, in the profile it belongs to.
    func open(_ userInfo: [AnyHashable: Any]) {
        let store = ProfileStore.shared
        guard let (profileId, target) = PlannedNotification.read(userInfo),
              store.profiles.contains(where: { $0.id == profileId }) else { return }
        store.request(profileId, target: target)
    }

    static func openSystemSettings() {
        guard let address = URL(string: UIApplication.openNotificationSettingsURLString) else { return }
        UIApplication.shared.open(address)
    }
}

import Foundation
import UserNotifications

/// A notification the app plans itself, without any server.
struct PlannedNotification: Equatable {
    enum Kind: String, CaseIterable {
        case reminder, expiry, episodes
    }

    private static let profileKey = "profile"
    private static let targetKey = "target"

    let kind: Kind
    /// Only one with the same kind and id is pending per profile.
    let id: String
    let title: String
    let body: String
    let date: Date
    let target: AppTarget

    static func identifier(_ kind: Kind, id: String, profileId: String) -> String {
        "\(kind.rawValue)/\(profileId)/\(id)"
    }

    /// `showsProfile` if more than one person uses the app.
    func request(for profile: Profile, showsProfile: Bool, now: Date = Date()) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        if showsProfile { content.subtitle = profile.name }
        content.userInfo = [Self.profileKey: profile.id, Self.targetKey: (try? JSONEncoder().encode(target)) ?? Data()]
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, date.timeIntervalSince(now)), repeats: false)
        return UNNotificationRequest(identifier: Self.identifier(kind, id: id, profileId: profile.id), content: content, trigger: trigger)
    }

    /// Who and what a tapped notification is about.
    static func read(_ userInfo: [AnyHashable: Any]) -> (profileId: String, target: AppTarget)? {
        guard let profileId = userInfo[profileKey] as? String, let data = userInfo[targetKey] as? Data,
              let target = try? JSONDecoder().decode(AppTarget.self, from: data) else { return nil }
        return (profileId, target)
    }
}

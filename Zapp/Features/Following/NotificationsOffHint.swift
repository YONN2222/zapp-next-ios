import SwiftUI

/// Says why no notification comes, with the way to change it.
struct NotificationsOffHint: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PanelText(String(localized: "notifications_off"))
            Button("notifications_settings") { LocalNotifications.openSystemSettings() }.sideButton()
        }
    }
}

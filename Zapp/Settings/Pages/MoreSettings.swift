import SwiftUI

/// What few people need.
struct MoreSettings: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.scenePhase) private var scenePhase
    @State private var areNotificationsRefused = false

    var body: some View {
        SettingsForm {
            Section {
                // The classic mode has no home and another search
                if !settings.classicMode { SettingsPageLink(page: .home) }
                SettingsPageLink(page: .live)
                SettingsPageLink(page: settings.classicMode ? .classic : .search)
                SettingsPageLink(page: .sources)
                Button { LocalNotifications.openSystemSettings() } label: {
                    LabeledContent {
                        Image(systemName: "arrow.up.right")
                    } label: {
                        Text("notifications")
                        if areNotificationsRefused { Text("notifications_off") }
                    }
                }
                SettingsPageLink(page: .history)
                SettingsPageLink(page: .general)
            }
            UsageSettings()
        }
        .navigationTitle("more")
        // Again after the user comes back from the system settings
        .task(id: scenePhase) { areNotificationsRefused = await LocalNotifications.shared.isRefused() }
    }
}

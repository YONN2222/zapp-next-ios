import SwiftUI

/// The first page of the settings, everything else is one level deeper.
struct SettingsView: View {
    @EnvironmentObject private var navigator: Navigator
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack(path: $navigator.settingsPath) {
            page
                .navigationDestination(for: SettingsPage.self) { $0.content }
        }
    }

    private var page: some View {
        SettingsForm {
            Section {
                SettingsPageLink(page: .profiles, icon: "person.2")
                SettingsPageLink(page: .player, icon: "play.circle")
                SettingsPageLink(page: .appearance, icon: "paintbrush")
                SettingsPageLink(page: .downloads, icon: BuildConfiguration.downloadsEnabled ? "arrow.down.circle" : "internaldrive")
                SettingsPageLink(page: .backup, icon: "arrow.triangle.2.circlepath")
                Toggle(isOn: $settings.classicMode) {
                    Label {
                        Text("classic_mode")
                        Text("classic_mode_summary")
                    } icon: {
                        Image(systemName: "list.bullet")
                    }
                }
                SettingsPageLink(page: .more, icon: "ellipsis.circle")
                SettingsPageLink(page: .about, icon: "info.circle")
            }
        }
        .navigationTitle("settings_title")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("close", systemImage: "xmark") { dismiss() }.accessibilityIdentifier("settings-close")
            }
        }
    }
}

struct SettingsPageLink: View {
    let page: SettingsPage
    var icon: String?

    var body: some View {
        NavigationLink(value: page) {
            if let icon {
                Label(page.title, systemImage: icon)
            } else {
                Text(page.title)
            }
        }
        .accessibilityIdentifier("settings-\(page.rawValue)")
    }
}

#Preview {
    SettingsView()
        .session(ProfileStore.shared.session)
}

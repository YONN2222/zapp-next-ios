import SwiftUI

struct AboutPage: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var navigator: Navigator

    var body: some View {
        SettingsForm {
            Section {
                infoRow("settings_version", key: "CFBundleShortVersionString")
                infoRow("settings_build", key: "CFBundleVersion")
            } footer: {
                Text("about_fork").font(.barlow(.footnote))
            }
            Section {
                Button("settings_show_onboarding") {
                    settings.hasCompletedOnboarding = false
                    navigator.showsSettings = false
                }
                link("settings_install_guide_title", to: String(localized: "settings_install_guide_address"))
                    .accessibilityIdentifier("settings-install-guide")
                link("settings_community_ios_title", to: "https://github.com/YONN2222/zapp-next-ios")
                link("settings_community_android_title", to: "https://github.com/mediathekview/zapp")
                link("settings_mediathek_api_title", to: "https://mediathekview.de")
                    .accessibilityIdentifier("settings-mediathek-link")
            }
        }
        .navigationTitle("settings_about")
    }

    @ViewBuilder
    private func link(_ title: LocalizedStringKey, to address: String) -> some View {
        if let url = URL(string: address) {
            Link(destination: url) {
                LabeledContent {
                    Image(systemName: "arrow.up.right")
                } label: {
                    Text(title)
                }
            }
        }
    }

    private func infoRow(_ title: LocalizedStringKey, key: String) -> some View {
        LabeledContent(title) {
            Text(verbatim: Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "")
        }
    }
}

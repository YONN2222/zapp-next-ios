import SwiftUI

/// The pages of the settings.
enum SettingsPage: String, CaseIterable, Hashable {
    case profiles, player, appearance, downloads, backup, more, about
    case home, homeRows, live, search, classic, sources, history, general

    var title: LocalizedStringKey {
        switch self {
        case .profiles: "profiles"
        case .downloads: BuildConfiguration.downloadsEnabled ? "personal_downloads" : "storage"
        case .backup: "backup_and_sync"
        case .more: "more"
        case .about: "settings_about"
        case .homeRows: "more_rows"
        case .history: "history"
        case .general: "general"
        case .sources: "broadcasters"
        case .appearance: "appearance"
        case .home: "nav_home"
        case .live: "nav_live"
        case .search: "nav_search"
        case .classic: "classic_mode"
        case .player: "playback"
        }
    }

    @ViewBuilder
    var content: some View {
        switch self {
        case .profiles: ProfilesPage()
        case .downloads: DownloadSettings()
        case .backup: BackupPage()
        case .more: MoreSettings()
        case .about: AboutPage()
        case .homeRows: HomeRowsSettings()
        case .history: HistorySettings()
        case .general: GeneralSettings()
        case .sources: SourceSettings()
        case .appearance: AppearanceSettings()
        case .home: HomeSettings()
        case .live: LiveSettings()
        case .search: SearchSettings()
        case .classic: ClassicSettings()
        case .player: PlayerSettings()
        }
    }
}

/// The grouped list of the system in our font. A white switch would hide its white knob.
struct SettingsForm<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        Form { content }
            .font(.barlow(.body))
            .toggleStyle(.grey)
    }
}

extension ToggleStyle where Self == SwitchToggleStyle {
    /// As light as the white knob allows (contrast 3.0), and 1.9 against the track of a switch that is off.
    static var grey: SwitchToggleStyle { SwitchToggleStyle(tint: Color(white: 0.58)) }
}

/// Title, content and the reset button of one page.
struct SettingsPageView<Content: View>: View {
    @EnvironmentObject private var settings: AppSettings
    let page: SettingsPage
    var canReset = true
    /// Shows the handles of an `ArrangeSection`. Links do nothing on such a page, use buttons.
    var arranges = false
    @ViewBuilder let content: Content
    @State private var asksForReset = false

    var body: some View {
        SettingsForm {
            content
            if canReset {
                Section {
                    Button("reset") { asksForReset = true }
                        .accessibilityIdentifier("settings-reset")
                        .confirmationDialog("reset", isPresented: $asksForReset, titleVisibility: .visible) {
                            Button("reset", role: .destructive) { withAnimation { settings.reset(page) } }
                        } message: {
                            Text("reset_page_question")
                        }
                }
            }
        }
        .environment(\.editMode, .constant(arranges ? .active : .inactive))
        .navigationTitle(page.title)
    }
}

import SwiftUI

struct HomeSettings: View {
    @EnvironmentObject private var navigator: Navigator
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        SettingsPageView(page: .home, arranges: true) {
            Section {
                Toggle("hero_visible", isOn: $settings.showsHero)
                Toggle("hero_auto", isOn: $settings.changesHero)
                // A link does nothing while the list is being arranged
                Button { navigator.settingsPath.append(.homeRows) } label: {
                    LabeledContent {
                        Image(systemName: "chevron.right")
                    } label: {
                        Text(SettingsPage.homeRows.title)
                    }
                }
                .accessibilityIdentifier("settings-homeRows")
            }
            HomeRowsSection(heading: "customize_home", showsExtra: false)
        }
    }
}

/// Own rows, collections and the rows that are off by default.
struct HomeRowsSettings: View {
    var body: some View {
        SettingsPageView(page: .homeRows, canReset: false, arranges: true) {
            OwnRowsSection()
            HomeRowsSection(heading: nil, showsExtra: true)
        }
    }
}

private struct HomeRowsSection: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var ownRows: OwnRowStore
    let heading: LocalizedStringKey?
    let showsExtra: Bool

    var body: some View {
        ArrangeSection(
            heading: heading,
            keys: HomeLayout.keys(ownRows: ownRows.rows),
            arrangement: Binding(get: { HomeLayout.arrangement(settings.homeRows) }, set: { settings.homeRows = $0 }),
            isPart: { isExtra($0) == showsExtra },
            title: { HomeLayout.title(of: $0, ownRows: ownRows.rows) }
        )
    }

    /// A row that is off by default comes to the others as soon as it is switched on.
    private func isExtra(_ key: String) -> Bool {
        HomeLayout.moreKeys.contains(key) && HomeLayout.arrangement(settings.homeRows).hidden.contains(key)
    }
}

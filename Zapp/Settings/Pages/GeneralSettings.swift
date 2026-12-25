import SwiftUI

struct GeneralSettings: View {
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        SettingsPageView(page: .general, arranges: true) {
            // The classic mode always opens on live
            if !settings.classicMode {
                Section {
                    Picker("start_page", selection: $settings.startPage) {
                        ForEach(StartPage.allCases, id: \.self) { page in
                            switch page {
                            case .home: Text("nav_home")
                            case .live: Text("nav_live")
                            case .search: Text("nav_search")
                            case .myList: Text("nav_my_list")
                            case .lastOpened: Text("last_opened")
                            }
                        }
                    }
                }
            }
            ArrangeSection(
                heading: "bottom_bar",
                keys: MainDestination.allCases.map(\.rawValue),
                arrangement: $settings.bottomBar,
                canHide: { $0 != MainDestination.home.rawValue && settings.bottomBar.hidden.count < MainDestination.allCases.count - 2 },
                title: { MainDestination(rawValue: $0).map { String(localized: $0.name) } ?? "" },
                label: { key in MainDestination(rawValue: key).map { Image(systemName: $0.icon) } }
            )
        }
    }
}

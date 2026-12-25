import SwiftUI

struct AppearanceSettings: View {
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        SettingsPageView(page: .appearance) {
            Section {
                Picker("card_size", selection: $settings.cardSize) {
                    ForEach(CardSize.allCases, id: \.self) { size in
                        switch size {
                        case .small: Text("size_small")
                        case .normal: Text("size_normal")
                        case .large: Text("size_large")
                        }
                    }
                }
                Toggle("card_titles", isOn: $settings.showsCardTitles)
            }
        }
    }
}

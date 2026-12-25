import SwiftUI

/// Shows the current season and lets the user pick another one, if there is more than one.
struct SeasonPicker: View {
    let seasons: [UnitedSeason]
    let selectedIndex: Int
    let onPick: (Int) -> Void

    var body: some View {
        if seasons.count > 1 {
            Menu {
                Picker("season", selection: Binding(get: { selectedIndex }, set: onPick)) {
                    ForEach(seasons.indices, id: \.self) { Text(seasons[$0].title).tag($0) }
                }
            } label: {
                Label(seasons[selectedIndex].title, systemImage: "chevron.up.chevron.down").labelStyle(.titleAndIcon)
            }
            .menuStyle(.button)
            .chipButton()
            .sensoryFeedback(.selection, trigger: selectedIndex)
            .accessibilityIdentifier("season-picker")
        }
    }
}

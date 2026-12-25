import SwiftUI

struct ClassicSettings: View {
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        SettingsPageView(page: .classic) {
            Section {
                Picker("row_look", selection: $settings.classicRowLook) {
                    ForEach(ClassicRowLook.allCases, id: \.self) { look in
                        switch look {
                        case .compact: Text("look_compact")
                        case .normal: Text("size_normal")
                        case .withPicture: Text("look_with_picture")
                        }
                    }
                }
                Picker("tap_action", selection: $settings.classicTap) {
                    ForEach(ClassicTap.allCases, id: \.self) { tap in
                        Text(tap == .details ? "tap_details" : "tap_play")
                    }
                }
                Picker("sort_order", selection: $settings.classicOrder) {
                    ForEach(SortOrder.allCases, id: \.self) { Text($0.title) }
                }
                StandardFilterRow(limits: $settings.classicStandard, sources: MediathekChannel.allCases.map(\.rawValue))
            }
            Section {
                ForEach(ClassicFact.allCases, id: \.self) { fact in
                    Toggle(isOn: shows(fact)) { Text(fact.title) }
                }
            } header: {
                Text("shown_facts").font(.barlow(.headline))
            }
        }
    }

    private func shows(_ fact: ClassicFact) -> Binding<Bool> {
        Binding(
            get: { !settings.classicHiddenFacts.keys.contains(fact.rawValue) },
            set: { isShown in
                if isShown {
                    settings.classicHiddenFacts.keys.remove(fact.rawValue)
                } else {
                    settings.classicHiddenFacts.keys.insert(fact.rawValue)
                }
            }
        )
    }
}

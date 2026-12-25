import SwiftUI

struct SearchSettings: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var searches: SearchHistoryStore
    @State private var asksToForget = false

    /// Switching off also deletes the stored searches, so it asks first.
    private var remembers: Binding<Bool> {
        Binding(
            get: { settings.remembersSearches },
            set: { isOn in
                if !isOn && !searches.entries.isEmpty {
                    asksToForget = true
                } else {
                    settings.remembersSearches = isOn
                }
            }
        )
    }

    var body: some View {
        SettingsPageView(page: .search, arranges: true) {
            Section {
                // The catalog knows no dates, so it can not put the newest first
                Picker("sort_order", selection: $settings.searchOrder) {
                    ForEach([SortOrder.relevance, .shortest, .longest], id: \.self) { Text($0.title) }
                }
                StandardFilterRow(
                    limits: $settings.searchStandard,
                    sources: settings.sources.visible(Broadcaster.allCases.map(\.rawValue))
                )
                Toggle("remember_searches", isOn: remembers)
            }
            ArrangeSection(
                heading: "search_sections",
                keys: SearchSection.allCases.map(\.rawValue),
                arrangement: $settings.searchSections,
                title: { SearchSection(rawValue: $0)?.title ?? "" }
            )
        }
        .confirmationDialog("remember_searches", isPresented: $asksToForget, titleVisibility: .visible) {
            Button("delete", role: .destructive) {
                settings.remembersSearches = false
                searches.clear()
            }
        } message: {
            Text("delete_searches_message")
        }
    }
}

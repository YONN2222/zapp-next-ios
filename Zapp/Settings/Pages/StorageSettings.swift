import SwiftUI

struct DownloadSettings: View {
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        SettingsForm {
            if BuildConfiguration.downloadsEnabled {
                Section {
                    Toggle("settings_download_wifi_only_title", isOn: $settings.downloadOverWifiOnly)
                }
            }
            DeleteSection(ids: ["downloads", "cache"])
        }
        .navigationTitle(SettingsPage.downloads.title)
    }
}

struct HistorySettings: View {
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        SettingsForm {
            Section {
                Toggle(isOn: $settings.remembersHistory) {
                    Text("remember_history")
                    Text("remember_history_description")
                }
            }
            DeleteSection(ids: ["history", "continue", "saved", "searches"])
        }
        .navigationTitle("history")
    }
}

/// Rows that delete something after asking.
private struct DeleteSection: View {
    @EnvironmentObject private var library: MediathekRepository
    @EnvironmentObject private var savedItems: SavedItemStore
    @EnvironmentObject private var searches: SearchHistoryStore
    @EnvironmentObject private var history: HistoryStore
    let ids: [String]
    /// The id of the row that asks.
    @State private var asked: String?
    @State private var cacheBytes = 0

    var body: some View {
        let actions = DestructiveAction.all(library: library, savedItems: savedItems, searches: searches, history: history)
        Section {
            ForEach(actions.filter { ids.contains($0.id) }) { action in
                Button { asked = action.id } label: {
                    LabeledContent {
                        Text(verbatim: amount(of: action))
                    } label: {
                        Text(action.title).foregroundStyle(Color.zappSignal)
                    }
                }
                .disabled(action.count == 0)
                .accessibilityIdentifier("settings-delete-\(action.id)")
                .confirmationDialog(
                    action.title,
                    isPresented: Binding(get: { asked == action.id }, set: { if !$0 { asked = nil } }),
                    titleVisibility: .visible
                ) {
                    Button("delete", role: .destructive) {
                        Task {
                            await action.run()
                            cacheBytes = await ContentCache.standard.totalBytes()
                        }
                    }
                } message: {
                    Text(action.message)
                }
            }
        }
        .task { cacheBytes = await ContentCache.standard.totalBytes() }
    }

    private func amount(of action: DestructiveAction) -> String {
        switch action.count {
        case nil: Int64(cacheBytes).formatted(.byteCount(style: .file))
        case 0: ""
        case let count? where action.id == "searches": String(localized: "\(count) searches")
        case let count?: String(localized: "\(count) titles")
        }
    }
}

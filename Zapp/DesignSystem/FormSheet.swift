import SwiftUI

/// A form of the system on a sheet, with a button to close it and one that finishes.
struct FormSheet<Content: View, Action: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: LocalizedStringKey
    @ViewBuilder let content: Content
    @ViewBuilder let action: Action

    var body: some View {
        NavigationStack {
            SettingsForm { content }
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("close", systemImage: "xmark") { dismiss() }.accessibilityIdentifier("sheet-close")
                    }
                    ToolbarItem(placement: .confirmationAction) { action }
                }
        }
        .presentationDetents([.medium, .large])
    }
}

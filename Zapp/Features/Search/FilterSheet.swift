import SwiftUI

/// Sources and length. Every change works at once.
struct FilterSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: LocalizedStringKey
    @Binding var limits: SearchLimits
    let sources: [String]
    private let lengths = [0, 10, 30, 60, 90]

    var body: some View {
        NavigationStack {
            Form {
                Section("mediathek_filter_length") {
                    lengthPicker("mediathek_filter_min", $limits.minMinutes)
                    lengthPicker("mediathek_filter_max", $limits.maxMinutes)
                }
                Section("mediathek_filter_channels") {
                    ForEach(sources, id: \.self) { source in
                        let isSelected = limits.sources.contains(source)
                        Button { limits.sources.formSymmetricDifference([source]) } label: {
                            HStack {
                                Text(verbatim: SearchLimits.name(of: source))
                                Spacer()
                                if isSelected { Image(systemName: "checkmark") }
                            }
                        }
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
            }
            .foregroundStyle(.primary)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("reset") { limits = SearchLimits() }.disabled(!limits.isActive)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("done") { dismiss() }.accessibilityIdentifier("sheet-close")
                }
            }
        }
        .sensoryFeedback(.selection, trigger: limits)
        .presentationDetents([.medium, .large])
    }

    private func lengthPicker(_ title: LocalizedStringKey, _ minutes: Binding<Int>) -> some View {
        Picker(title, selection: minutes) {
            // A standard filter of another app version can have any length
            ForEach(Set(lengths + [minutes.wrappedValue]).sorted(), id: \.self) { length in
                Text(length == 0 ? "no_limit" : "\(length) minutes").tag(length)
            }
        }
    }
}

/// The standard filter of a settings page, chosen on the same sheet as during a search.
struct StandardFilterRow: View {
    @Binding var limits: SearchLimits
    let sources: [String]
    @State private var isOpen = false

    var body: some View {
        Button {
            isOpen = true
        } label: {
            LabeledContent {
                Image(systemName: "chevron.right")
            } label: {
                Text("standard_filter")
                if limits.isActive { Text(limits.parts.map(\.title).joined(separator: ", ")) }
            }
        }
        .accessibilityIdentifier("standard-filter")
        .sheet(isPresented: $isOpen) { FilterSheet(title: "standard_filter", limits: $limits, sources: sources) }
    }
}

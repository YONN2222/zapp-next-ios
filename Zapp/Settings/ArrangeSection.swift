import SwiftUI

/// Entries the user can move and hide, on a `SettingsPageView` that arranges. Hidden ones stay in their place.
struct ArrangeSection<Label: View>: View {
    var heading: LocalizedStringKey?
    var footer: LocalizedStringKey?
    /// In the default order.
    let keys: [String]
    @Binding var arrangement: Arrangement
    /// Those that this section shows, the others keep their places.
    var isPart: (String) -> Bool = { _ in true }
    /// Whether an entry may be hidden now.
    var canHide: (String) -> Bool = { _ in true }
    let title: (String) -> String
    @ViewBuilder let label: (String) -> Label

    var body: some View {
        let ordered = arrangement.ordered(keys).filter(isPart)
        Section {
            ForEach(ordered, id: \.self) { key in
                row(key, index: ordered.firstIndex(of: key) ?? 0, count: ordered.count)
            }
            .onMove { source, destination in arrangement.move(ordered, of: keys, from: source, to: destination) }
            .sensoryFeedback(.selection, trigger: arrangement)
        } header: {
            if let heading { Text(heading).font(.barlow(.headline)) }
        } footer: {
            if let footer { Text(footer).font(.barlow(.footnote)) }
        }
    }

    private func row(_ key: String, index: Int, count: Int) -> some View {
        let isHidden = arrangement.hidden.contains(key)
        return HStack(spacing: 12) {
            label(key).opacity(isHidden ? 0.45 : 1)
            Text(title(key))
                .frame(maxWidth: .infinity, alignment: .leading)
                .opacity(isHidden ? 0.45 : 1)
            let isLocked = !isHidden && !canHide(key)
            Button {
                withAnimation { arrangement.setHidden(!isHidden, key, of: keys) }
            } label: {
                Image(systemName: isHidden ? "eye.slash" : "eye").frame(width: 44, height: 44).contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .disabled(isLocked)
            .accessibilityLabel(Text(isHidden ? "show_entry \(title(key))" : "hide_entry \(title(key))"))
            .accessibilityIdentifier("toggle-\(key)")
        }
        .accessibilityElement(children: .contain)
        .accessibilityActions {
            if index > 0 { Button("move_up") { move(from: index, to: index - 1) } }
            if index < count - 1 { Button("move_down") { move(from: index, to: index + 2) } }
        }
    }

    private func move(from index: Int, to destination: Int) {
        arrangement.move(arrangement.ordered(keys).filter(isPart), of: keys, from: [index], to: destination)
    }
}

extension ArrangeSection where Label == EmptyView {
    init(
        heading: LocalizedStringKey? = nil,
        footer: LocalizedStringKey? = nil,
        keys: [String],
        arrangement: Binding<Arrangement>,
        isPart: @escaping (String) -> Bool = { _ in true },
        canHide: @escaping (String) -> Bool = { _ in true },
        title: @escaping (String) -> String
    ) {
        self.init(
            heading: heading, footer: footer, keys: keys, arrangement: arrangement, isPart: isPart, canHide: canHide, title: title,
            label: { _ in EmptyView() }
        )
    }
}

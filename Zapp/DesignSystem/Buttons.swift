import SwiftUI

/// The buttons of the system: glass from iOS 26 on, flat before that.
extension View {
    /// The one main action of a page, white and as wide as there is room.
    func mainButton() -> some View {
        systemButton(isFilled: true).fillsWidth().controlSize(.large)
    }

    /// Everything next to the main action.
    func sideButton() -> some View {
        systemButton().fillsWidth().controlSize(.large)
    }

    /// As wide as its text, for rows of buttons. The selected one is filled.
    func chipButton(isSelected: Bool = false) -> some View {
        systemButton(isFilled: isSelected)
    }

    /// For a single symbol.
    func roundButton(_ size: ControlSize = .large) -> some View {
        systemButton(shape: .circle).labelStyle(SquareIconLabelStyle()).controlSize(size)
    }

    @ViewBuilder
    private func systemButton(isFilled: Bool = false, shape: ButtonBorderShape = .capsule) -> some View {
        let button = font(.barlow(.headline)).buttonBorderShape(shape)
        if #available(iOS 26, *) {
            if isFilled {
                button.buttonStyle(.glassProminent).tint(.white).modifier(TextOnWhite())
            } else {
                button.buttonStyle(.glass)
            }
        } else if isFilled {
            button.buttonStyle(.borderedProminent).tint(.white).modifier(TextOnWhite())
        } else {
            button.buttonStyle(.bordered)
        }
    }

    @ViewBuilder
    private func fillsWidth() -> some View {
        if #available(iOS 26, *) { buttonSizing(.flexible) } else { self }
    }
}

/// A button that is off is dark, black text could not be read on it.
private struct TextOnWhite: ViewModifier {
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content.foregroundStyle(isEnabled ? Color.black : Color.white.opacity(0.5))
    }
}

/// A wide symbol would make an oval out of the circle.
private struct SquareIconLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        Label(configuration).labelStyle(.iconOnly).frame(width: 24, height: 24)
    }
}

#Preview {
    VStack(spacing: 16) {
        Button("play") {}.mainButton()
        Button("add_to_list") {}.sideButton()
        Button("category_series") {}.chipButton()
        Button("more", systemImage: "ellipsis") {}.roundButton()
    }
    .padding()
}

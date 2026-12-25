import SwiftUI

extension View {
    /// For pages with a large picture under the navigation bar: the picture stays clear,
    /// and after scrolling the system covers the content behind the buttons.
    /// `distance` is how far the page can move before something of it reaches the buttons and the title.
    func pictureUnderBar(clearFor distance: CGFloat = 100) -> some View {
        modifier(PictureUnderBar(distance: distance))
    }
}

private struct PictureUnderBar: ViewModifier {
    let distance: CGFloat
    @State private var isScrolled = false

    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content
                .scrollEdgeEffectStyle(.hard, for: .top)
                .scrollEdgeEffectHidden(!isScrolled, for: .top)
                .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > distance } action: { _, isScrolled in
                    self.isScrolled = isScrolled
                }
        } else {
            content
        }
    }
}

import SwiftUI

/// Measures that more than one component or screen uses.
enum Layout {
    /// Wider screens have more room at the sides and show landscape images.
    static let wideWidth: CGFloat = 600
    static let itemSpacing: CGFloat = 10
    static let rowTopSpacing: CGFloat = 24
    static let rowTitleSpacing: CGFloat = 12
    static let coverCornerRadius: CGFloat = 14
    static let panelCornerRadius: CGFloat = 28
    /// Free space at the end of scrolling pages.
    static let pageBottomSpacing: CGFloat = 24

    static func pageMargin(_ width: CGFloat) -> CGFloat { width > wideWidth ? 32 : 18 }
}

extension EnvironmentValues {
    /// Space between the content and the sides of the screen, set by the main view.
    @Entry var pageMargin: CGFloat = 18
}

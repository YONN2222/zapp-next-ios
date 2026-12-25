import SwiftUI

/// Cards below each other: 3 posters or 2 landscape cards per line on phones, more on wide screens. Follows the chosen size.
struct CardGrid<Cards: View>: View {
    @Environment(\.pageMargin) private var pageMargin
    @Environment(\.cardSize) private var cardSize
    @Environment(\.dynamicTypeSize) private var typeSize
    let isPoster: Bool
    @ViewBuilder let cards: Cards
    @State private var width: CGFloat = 0

    private var columnCount: Int {
        if width > Layout.wideWidth {
            return max(2, Int(width / ((isPoster ? 160 : 250) * cardSize.scale)))
        }
        // Large texts below landscape images need the whole width
        if typeSize.isAccessibilitySize && !isPoster { return 1 }
        return switch cardSize {
        case .small: isPoster ? 4 : 2
        case .normal: isPoster ? 3 : 2
        case .large: isPoster ? 2 : 1
        }
    }

    var body: some View {
        let column = GridItem(.flexible(), spacing: Layout.itemSpacing, alignment: .top)
        LazyVGrid(columns: Array(repeating: column, count: columnCount), alignment: .leading, spacing: 18) {
            cards
        }
        .padding(.horizontal, pageMargin)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}

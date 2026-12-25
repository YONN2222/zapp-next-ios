import SwiftUI

extension View {
    /// Fine edge that looks as if light falls on it from the top left, like on app icons.
    func lightEdge(_ shape: some InsettableShape, width: CGFloat) -> some View {
        overlay {
            shape
                .strokeBorder(
                    LinearGradient(stops: [
                        .init(color: .white.opacity(0.65), location: 0),
                        .init(color: .white.opacity(0.12), location: 0.33),
                        .init(color: .white.opacity(0.05), location: 0.66),
                        .init(color: .white.opacity(0.35), location: 1)
                    ], startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: width
                )
                .allowsHitTesting(false)
        }
    }

    /// The look of all pictures: round corners, light edge and a soft sheen. Without real glass,
    /// so rows with many pictures scroll smoothly.
    func cover(cornerRadius: CGFloat = Layout.coverCornerRadius) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return overlay {
            LinearGradient(colors: [.white.opacity(0.18), .clear], startPoint: .topLeading, endPoint: UnitPoint(x: 0.5, y: 0.45))
                .allowsHitTesting(false)
        }
        .clipShape(shape)
        .lightEdge(shape, width: 1.25)
    }
}

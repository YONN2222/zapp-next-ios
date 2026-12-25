import SwiftUI

extension View {
    /// Glass behind something that floats above a picture or a video and is no button.
    @ViewBuilder
    func glassSurface(in shape: some Shape) -> some View {
        if #available(iOS 26, *) {
            glassEffect(.regular, in: shape).environment(\.colorScheme, .dark)
        } else {
            background(.regularMaterial, in: shape).environment(\.colorScheme, .dark)
        }
    }
}

/// Glass elements next to each other. Liquid Glass draws them together.
struct GlassGroup<Content: View>: View {
    var spacing: CGFloat = 8
    @ViewBuilder let content: Content

    var body: some View {
        if #available(iOS 26, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
    }
}

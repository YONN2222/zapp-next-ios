import SwiftUI

/// The mark of the app in one colour.
struct ZappMark: View {
    let size: CGFloat

    var body: some View {
        Image(.Icons.zapp)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

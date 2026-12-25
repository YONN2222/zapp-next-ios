import SwiftUI

struct WatchProgressBar: View {
    /// From 0 to 1.
    let progress: Double

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Color.zappProgressTrack
                Color.white.frame(width: geometry.size.width * min(max(progress, 0), 1))
            }
        }
        .frame(height: 4)
        .clipShape(.rect(cornerRadius: 2))
        .accessibilityElement()
        .accessibilityValue(Text(min(max(progress, 0), 1), format: .percent.precision(.fractionLength(0))))
    }
}

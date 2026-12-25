import SwiftUI

extension Color {
    static let zappBackground = Color.black
    /// Only for the live dot, delete actions and errors. Everything else is black, white and glass.
    static let zappSignal = Color(red: 1, green: 69 / 255, blue: 58 / 255)
    static let zappSecondaryText = Color.white.opacity(0.7)
    static let zappSurface = Color.white.opacity(0.11)
    /// Dark enough to be seen on bright pictures.
    static let zappProgressTrack = Color.black.opacity(0.5)
}

import SwiftUI

extension EnvironmentValues {
    @Entry var cardSize = CardSize.normal
    @Entry var showsCardTitles = true
    /// A picture does not have to name its show then while it is loading.
    @Entry var isTitleBelow = false
}

extension View {
    /// Hands font, colour and the chosen look to everything below. Needed once per window and for the player.
    func appearance(_ settings: AppSettings) -> some View {
        font(.barlow(.body))
            .tint(.white)
            .environment(\.cardSize, settings.cardSize)
            .environment(\.showsCardTitles, settings.showsCardTitles)
    }
}

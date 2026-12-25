import SwiftUI

/// Shows that a video is being prepared or why it can not be played.
struct PlaybackStatusView: View {
    @EnvironmentObject private var playback: PlaybackStarter

    var body: some View {
        if let error = playback.error {
            let text = playbackErrorText(error)
            Text(text)
                .font(.barlow(.headline))
                .multilineTextAlignment(.center)
                .foregroundStyle(.white)
                .padding(20)
                .frame(maxWidth: 360)
                .fixedSize(horizontal: false, vertical: true)
                .glassSurface(in: .rect(cornerRadius: Layout.panelCornerRadius))
                .padding(24)
                .task(id: text) {
                    AccessibilityNotification.Announcement(text).post()
                    try? await Task.sleep(for: .seconds(4))
                    playback.dismissError()
                }
        } else if playback.isLoading {
            ProgressView().controlSize(.large)
                .padding(20)
                .glassSurface(in: .circle)
        }
    }
}

/// Says in one line why a video can not be played.
func playbackErrorText(_ error: any Error) -> String {
    switch error {
    case VideoBlockedError.region:
        String(localized: "geo_blocked")
    case VideoBlockedError.age(let availableFrom):
        String(localized: "age_blocked \(availableFrom)")
    case CatalogError.noEpisodes:
        String(localized: "no_episodes")
    case CatalogError.resting(let source):
        String(localized: "broadcaster_resting \(source.name)")
    default:
        String(localized: "playback_failed")
    }
}

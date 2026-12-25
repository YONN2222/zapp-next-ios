import SwiftUI

/// Continues the video when tapped.
struct ContinueWatchingCard: View {
    @EnvironmentObject private var library: MediathekRepository
    @EnvironmentObject private var playback: PlaybackStarter
    let show: PersistedMediathekShow

    var body: some View {
        let video = show.show
        // The time comes first, because long titles are cut off
        let isPartOfSeries = !video.topic.isEmpty && video.topic != video.title
        let remaining = String(localized: "remaining_minutes \(show.remainingMinutes)")
        let facts = [Expiry.text(until: video.availableUntil), remaining, isPartOfSeries ? video.titleBesideSeries : nil]

        Button {
            playback.play(video)
        } label: {
            LandscapeCard(
                title: video.topic.isEmpty ? video.title : video.topic,
                subtitle: facts.compactMap { $0 }.joined(separator: ", "),
                progress: show.progress
            ) {
                ShowImage(show: show)
            }
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(role: .destructive) {
                library.removeContinueWatching(apiId: show.apiId)
            } label: {
                Label("personal_continue_remove", systemImage: "trash")
            }
        }
        .accessibilityIdentifier("continue-watching")
    }
}

import SwiftUI

/// The episode after the one that plays.
struct NextEpisode {
    let episode: Episode
    /// Loads what its start needs.
    let prepare: () -> Void
    let play: () -> Void
    var isPrepared = false
    /// The viewer wants to see the credits.
    var isDeclined = false
}

extension VideoPlayerManager {
    private static let preparationTime: TimeInterval = 60
    private static let cardTime: TimeInterval = 20

    private var startsNextEpisode: Bool {
        AppSettings.shared.playsNextEpisode && nextEpisode?.isDeclined == false
    }

    /// Seconds until the next episode starts by itself, nil while that is far away or not wanted.
    var nextEpisodeCountdown: Int? {
        let remaining = duration - currentTime
        guard startsNextEpisode, duration > 0, remaining <= Self.cardTime else { return nil }
        return Int(remaining.rounded(.up))
    }

    func prepareNextEpisode() {
        guard startsNextEpisode, nextEpisode?.isPrepared == false,
              duration > 0, duration - currentTime < Self.preparationTime else { return }
        nextEpisode?.isPrepared = true
        nextEpisode?.prepare()
    }

    func videoEnded() {
        currentTime = duration
        savePosition()
        if startsNextEpisode { nextEpisode?.play() }
    }
}

/// Offers the next episode while the credits run.
struct NextEpisodeCard: View {
    let episode: Episode
    let seconds: Int
    let onPlay: () -> Void
    let onDecline: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                CatalogImage(url: episode.item.landscapeImageUrl ?? episode.item.portraitImageUrl)
                    .frame(width: 128, height: 72)
                    .cover()
                VStack(alignment: .leading, spacing: 4) {
                    Text("next_episode_in \(seconds)")
                        .font(.barlow(.footnote))
                        .monospacedDigit()
                        .foregroundStyle(Color.zappSecondaryText)
                    Text(episode.numberedTitle).font(.barlow(.headline)).lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .combine)
            HStack(spacing: Layout.itemSpacing) {
                Button("play_now", action: onPlay)
                    .mainButton()
                    .accessibilityIdentifier("next-episode-play")
                Button("watch_credits", action: onDecline)
                    .sideButton()
                    .accessibilityIdentifier("next-episode-decline")
            }
        }
        .foregroundStyle(.white)
        .padding(16)
        .frame(maxWidth: 380)
        .glassSurface(in: .rect(cornerRadius: Layout.panelCornerRadius))
        .padding(16)
    }
}

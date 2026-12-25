import SwiftUI

/// Plays the episode when tapped, with a button to download it.
struct EpisodeRow: View {
    @EnvironmentObject private var library: MediathekRepository
    @EnvironmentObject private var playback: PlaybackStarter
    @Environment(\.pageMargin) private var pageMargin
    @Environment(\.dynamicTypeSize) private var typeSize
    let united: UnitedEpisode
    let progress: Double?
    /// All episodes that are listed together, to mark them at once.
    var season: [UnitedEpisode] = []
    /// Only useful if the episodes come from different broadcasters.
    var showsChannel = false
    var choice = SourceChoice()

    private var episode: Episode { united.shown }

    private var download: PersistedMediathekShow? { library.download(of: united.libraryIds) }
    private var isDownloaded: Bool { download?.isPlayable == true }

    private var facts: String {
        if united.isBlocked && !isDownloaded { return String(localized: "geo_blocked") }
        let minutes = episode.item.durationSeconds.flatMap { $0 >= 60 ? String(localized: "\($0 / 60) minutes") : nil }
        let channels = showsChannel ? united.offers.compactMap(\.item.channel).map(ChannelTable.shared.name(ofChannelNamed:)) : []
        return ([minutes, Expiry.text(until: united.availableUntil)].compactMap { $0 } + Set(channels).sorted()).joined(separator: ", ")
    }

    var body: some View {
        HStack(spacing: 6) {
            Button { playback.play(united.offers.map(\.item), choice: choice) } label: { content }
                .buttonStyle(.plain)
                .disabled(united.isBlocked && !isDownloaded)
                .contextMenu { watchedMenu }
                .accessibilityIdentifier("episode")
            if BuildConfiguration.downloadsEnabled && !united.isBlocked || download != nil {
                DownloadButton(showIds: united.libraryIds, compactFor: episode.numberedTitle) {
                    try await playback.loadShow(of: episode.item)
                }
            }
        }
        .padding(.horizontal, pageMargin)
        .padding(.top, 14)
    }

    /// By hand, for one episode or everything of the season that is on the page.
    @ViewBuilder
    private var watchedMenu: some View {
        let isWatched = progress.map { $0 >= 0.95 } ?? false
        Button {
            if isWatched { library.markUnwatched(united.offers.map(\.item)) } else { library.markWatched([episode.item]) }
        } label: {
            Label(isWatched ? "mark_unwatched" : "mark_watched", systemImage: isWatched ? "eye.slash" : "checkmark")
        }
        if season.count > 1 {
            Button { library.markWatched(season.map(\.shown.item)) } label: {
                Label("mark_season_watched", systemImage: "checkmark")
            }
        }
    }

    private var content: some View {
        // With large text the picture stands above, so the words get the whole width
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 14))

        return layout {
            CatalogImage(url: episode.item.landscapeImageUrl)
                .aspectRatio(16 / 9, contentMode: .fit)
                .overlay(alignment: .bottom) {
                    if let progress {
                        WatchProgressBar(progress: progress).padding(8)
                    }
                }
                .frame(width: 130)
                .cover()
            VStack(alignment: .leading, spacing: 0) {
                Text(episode.numberedTitle)
                    .font(.barlow(.headline))
                    .lineLimit(isLarge ? nil : 2)
                if !facts.isEmpty {
                    Text(facts)
                        .font(.barlow(.subheadline))
                        .foregroundStyle(Color.zappSecondaryText)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(.white)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

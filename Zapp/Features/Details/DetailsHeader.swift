import SwiftUI

/// Title, play button and texts of a series or a video.
struct DetailsHeader: View {
    @EnvironmentObject private var playback: PlaybackStarter
    @EnvironmentObject private var following: FollowStore
    @EnvironmentObject private var library: MediathekRepository
    @Environment(\.pageMargin) private var pageMargin
    @ObservedObject var model: DetailsModel
    let startedShows: [String: PersistedMediathekShow]
    let choice: SourceChoice
    let onRetry: () -> Void
    @State private var showsFullText = false

    private var playIds: [String] { model.playOffers.map(\.libraryId) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(model.item.title)
                .font(.barlow(.largeTitle))
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("details-title")
            HStack(spacing: 8) {
                Text(model.item.factsWithoutChannel).font(.barlow(.callout))
                if following.find(model.item) != nil {
                    Image(systemName: "bell.fill").accessibilityLabel(Text("following"))
                }
            }
            .foregroundStyle(Color.zappSecondaryText)
            .padding(.top, 12)
            SourceLine(model: model, onChange: onRetry)
            if let expiry = Expiry.text(until: model.video?.availableUntil) {
                Text(expiry).font(.barlow(.subheadline)).padding(.top, 6)
            }
            VStack(spacing: Layout.itemSpacing) {
                playButton
                download
            }
            .frame(maxWidth: 480)
            .padding(.top, 16)
            if let errorText {
                Text(errorText)
                    .font(.barlow(.subheadline))
                    .foregroundStyle(Color.zappSecondaryText)
                    .padding(.top, 10)
                if canRetry {
                    Button("try_again", action: onRetry)
                        .sideButton()
                        .frame(maxWidth: 480)
                        .padding(.top, 10)
                }
            }
            if let description = model.item.description {
                Button {
                    showsFullText.toggle()
                } label: {
                    Text(showsFullText ? description : description.withoutEmptyLines)
                        .font(.barlow(.body))
                        .lineLimit(showsFullText ? nil : 3)
                        .multilineTextAlignment(.leading)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .padding(.top, 14)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, pageMargin)
    }

    @ViewBuilder
    private var download: some View {
        if let video = model.downloadableVideo {
            DownloadButton(showIds: [video.id] + playIds) { try await playback.loadShow(video) }
        } else if library.download(of: playIds) != nil {
            DownloadButton(showIds: playIds) { try await playback.loadShow(of: model.playOffers[0]) }
        } else if BuildConfiguration.downloadsEnabled {
            if model.hasNoDownload {
                ZStack(alignment: .leading) {
                    // As high as the button that was here while it was loading, so nothing jumps
                    waitingButton.hidden()
                    // A missing button alone looks like a fault
                    Text("download_not_offered")
                        .font(.barlow(.subheadline))
                        .foregroundStyle(Color.zappSecondaryText)
                        .accessibilityIdentifier("download-not-offered")
                }
            } else if model.isDownloadOpen {
                waitingButton.accessibilityIdentifier("download-waiting")
            }
        }
    }

    private var waitingButton: some View {
        Button {} label: { Label("show_download", systemImage: "arrow.down.to.line") }
            .sideButton()
            .disabled(true)
    }

    private var playButton: some View {
        Button {
            playback.play(model.playOffers, choice: choice)
        } label: {
            Label(playTitle, systemImage: "play.fill")
        }
        .mainButton()
        .disabled(!canPlay)
        .accessibilityIdentifier("details-play")
    }

    private var playTitle: LocalizedStringKey {
        let isStarted = playIds.contains { startedShows[$0]?.isFinished == false }
        if let number = model.nextEpisode?.number {
            return isStarted ? "continue_episode \(number)" : "play_episode \(number)"
        }
        return isStarted ? "continue_watching" : "play"
    }

    private var canPlay: Bool {
        if playIds.contains(where: { playback.download(of: $0) != nil }) { return true }
        if model.videoError != nil { return false }
        return model.item.kind == .series ? model.nextEpisode != nil : model.video != nil
    }

    /// A blocked video stays blocked, everything else can work a moment later.
    private var canRetry: Bool {
        model.error != nil || model.videoError != nil && !(model.videoError is VideoBlockedError)
    }

    private var errorText: String? {
        if canPlay { return nil }
        if let error = model.videoError { return playbackErrorText(error) }
        return model.error == nil ? nil : String(localized: "catalog_unavailable")
    }
}

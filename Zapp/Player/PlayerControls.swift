import AVKit
import SwiftUI

/// Everything above the video: glass buttons at the top and in the middle, title, menus and timeline at the bottom.
struct PlayerControls: View {
    @ObservedObject var manager: VideoPlayerManager
    @ObservedObject var languages: PlayerLanguages
    @ObservedObject var pictureInPicture: PictureInPicture
    @Binding var isScrubbing: Bool
    let onClose: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea().allowsHitTesting(false)

            VStack(spacing: 12) {
                topRow
                Spacer()
                HStack(alignment: .bottom, spacing: 12) {
                    if let source = manager.source { PlayerTitle(source: source) }
                    Spacer(minLength: 12)
                    menus
                }
                PlayerTimeline(manager: manager, isScrubbing: $isScrubbing)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)

            centre
        }
        .foregroundStyle(.white)
    }

    private var topRow: some View {
        HStack(spacing: 12) {
            Button("player_error_close_button", systemImage: "xmark", action: onClose)
                .roundButton()
                .accessibilityIdentifier("player-close")
            Spacer()
            GlassGroup {
                HStack(spacing: 8) {
                    Button(
                        pictureInPicture.isActive ? "player_pip_button_stop" : "player_pip_button_start",
                        systemImage: pictureInPicture.isActive ? "pip.exit" : "pip.enter", action: pictureInPicture.toggle
                    )
                    .roundButton()
                    .disabled(!pictureInPicture.isPossible)
                    AirPlayButton()
                        .frame(width: 48, height: 48)
                        .glassSurface(in: .circle)
                }
            }
        }
        .labelStyle(.iconOnly)
    }

    private var centre: some View {
        GlassGroup(spacing: 36) {
            HStack(spacing: 36) {
                skipButton("gobackward.\(manager.skipLength)", action: manager.skipBackward)
                    .accessibilityLabel(Text("player_skip_backward \(manager.skipLength)"))
                Button(action: manager.togglePlayPause) {
                    Group {
                        if manager.phase == .loading {
                            ProgressView().controlSize(.large)
                        } else {
                            Image(systemName: manager.isPlaying ? "pause.fill" : "play.fill").font(.system(size: 34))
                        }
                    }
                    .frame(width: 52, height: 52)
                }
                .roundButton()
                .contentTransition(.symbolEffect(.replace))
                .accessibilityLabel(Text(manager.isPlaying ? "player_pause" : "play"))
                .accessibilityIdentifier("player-play-pause")
                skipButton("goforward.\(manager.skipLength)", action: manager.skipForward)
                    .accessibilityLabel(Text("player_skip_forward \(manager.skipLength)"))
            }
        }
        // The circles do not grow
        .dynamicTypeSize(.large)
    }

    private func skipButton(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 24)).frame(width: 36, height: 36)
        }
        .roundButton()
        // Keeps its place, so the button in the middle never moves
        .opacity(manager.canSeek ? 1 : 0)
        .disabled(!manager.canSeek)
        .accessibilityHidden(!manager.canSeek)
    }

    private var menus: some View {
        GlassGroup {
            HStack(spacing: 8) {
                if let nextEpisode = manager.nextEpisode {
                    Button("next_episode", systemImage: "forward.end.fill", action: nextEpisode.play)
                        .labelStyle(.titleAndIcon)
                        .chipButton()
                        .controlSize(.large)
                        .accessibilityIdentifier("player-next")
                }
                if manager.source?.file == nil { LanguageMenu(languages: languages).equatable() }
                PlayerMenu(manager: manager).equatable()
            }
        }
        .labelStyle(.iconOnly)
    }
}

/// Series and episode, or the channel and what is on.
private struct PlayerTitle: View {
    @EnvironmentObject private var playback: PlaybackStarter
    let source: PlaybackSource

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(source.title).font(.barlow(.title3))
            Group {
                if let id = source.channel?.id {
                    CurrentShow(channelId: id, fallback: source.subtitle)
                } else if let subtitle = source.subtitle {
                    Text(subtitle)
                }
            }
            .font(.barlow(.subheadline))
            .foregroundStyle(.white.opacity(0.8))
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

private struct CurrentShow: View {
    @ObservedObject private var guide = ProgramGuide.shared
    let channelId: String
    let fallback: String?

    var body: some View {
        TimelineView(.everyMinute) { context in
            Text(guide.current(channelId, at: context.date)?.title ?? fallback ?? "")
        }
        .task(id: channelId) { await guide.keepFresh([channelId], while: true) }
    }
}

/// Time until the sleep timer ends.
struct Countdown: View {
    let end: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            Text(playerTime(end.timeIntervalSince(context.date))).monospacedDigit()
        }
    }
}

/// Lets the user pick a TV or speaker.
private struct AirPlayButton: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.tintColor = .white
        view.activeTintColor = .white
        view.prioritizesVideoDevices = true
        return view
    }

    func updateUIView(_ view: AVRoutePickerView, context: Context) {}
}

/// Shown when a stream can not be loaded, also after several attempts.
struct PlayerErrorCard: View {
    let isLive: Bool
    let onRetry: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Text("player_error_title").font(.barlow(.title3))
            Text(isLive ? "player_error_live_unavailable" : "player_error_vod_unavailable")
                .font(.barlow(.body))
                .foregroundStyle(Color.zappSecondaryText)
                .multilineTextAlignment(.center)
            HStack(spacing: Layout.itemSpacing) {
                Button("player_error_retry_button", action: onRetry).mainButton()
                Button("close", action: onClose).sideButton()
            }
        }
        .foregroundStyle(.white)
        .padding(24)
        .frame(maxWidth: 420)
        .glassSurface(in: .rect(cornerRadius: Layout.panelCornerRadius))
        .padding(24)
    }
}

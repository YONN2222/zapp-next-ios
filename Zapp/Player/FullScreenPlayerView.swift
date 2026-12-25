import AVKit
import MediaAccessibility
import SwiftUI

/// The video with its controls.
struct FullScreenPlayerView: View {
    @EnvironmentObject private var playback: PlaybackStarter
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverOn
    @Environment(\.accessibilitySwitchControlEnabled) private var isSwitchControlOn
    @ObservedObject var manager = VideoPlayerManager.shared
    @StateObject private var pictureInPicture = PictureInPicture()
    @State private var showsControls = true
    /// Changes with every touch, so the controls stay a little longer.
    @State private var interactions = 0
    @State private var isScrubbing = false
    @State private var doubleTaps = 0
    /// Pinched until nothing black is left at the sides.
    @State private var fillsScreen = false
    /// How far the finger has pulled the video down to close it.
    @GestureState private var pulledDown: CGFloat = 0

    var body: some View {
        ZStack {
            Group {
                Color.black
                PlayerLayerView(player: manager.player, pictureInPicture: pictureInPicture, fillsScreen: fillsScreen)
                touchArea
            }
            // The video keeps its size, only the controls make room for the notch
            .ignoresSafeArea()
            SubtitleText(
                languages: manager.languages, videoSize: manager.player.currentItem?.presentationSize ?? .zero,
                isAboveControls: areControlsVisible
            )
            // Always there, because an open menu closes together with its button
            PlayerControls(
                manager: manager, languages: manager.languages, pictureInPicture: pictureInPicture, isScrubbing: $isScrubbing, onClose: close
            )
                .simultaneousGesture(TapGesture().onEnded { interactions += 1 })
                .opacity(areControlsVisible ? 1 : 0)
                .allowsHitTesting(areControlsVisible)
                .accessibilityHidden(!areControlsVisible)
            if !areControlsVisible, manager.phase == .loading, !manager.asksForMobileData {
                ProgressView().controlSize(.large).allowsHitTesting(false)
            }
            nextEpisodeCard
            if manager.phase == .failed {
                PlayerErrorCard(isLive: manager.isLive, onRetry: manager.retry, onClose: close)
            }
            PlaybackStatusView()
        }
        .offset(y: pulledDown)
        .animation(.snappy, value: pulledDown)
        .animation(.easeInOut(duration: 0.2), value: areControlsVisible)
        .animation(.easeInOut(duration: 0.2), value: manager.nextEpisodeCountdown == nil)
        .statusBarHidden(!areControlsVisible)
        .persistentSystemOverlays(areControlsVisible ? .automatic : .hidden)
        .defersSystemGestures(on: areControlsVisible ? [] : .bottom)
        // Larger texts would push each other out of a phone in landscape
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityAction(.escape, close)
        .accessibilityAction(.magicTap, manager.togglePlayPause)
        .mobileDataQuestion(manager, onClose: close)
        .task(id: hideTrigger) { await hideControlsLater() }
        .onChange(of: pictureInPicture.isActive) { _, isActive in manager.isInSmallWindow = isActive }
        .onChange(of: manager.isPlaying) { _, isPlaying in
            if !isPlaying { showsControls = true }
        }
    }

    /// Already there while it is invisible, so its picture is loaded in time.
    @ViewBuilder
    private var nextEpisodeCard: some View {
        if let nextEpisode = manager.nextEpisode, nextEpisode.isPrepared {
            let isVisible = manager.nextEpisodeCountdown != nil && manager.phase != .failed
                && (!areControlsVisible || needsControls)
            NextEpisodeCard(
                episode: nextEpisode.episode,
                seconds: manager.nextEpisodeCountdown ?? 0,
                onPlay: nextEpisode.play,
                onDecline: { manager.nextEpisode?.isDeclined = true }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            .opacity(isVisible ? 1 : 0)
            .allowsHitTesting(isVisible)
            .accessibilityHidden(!isVisible)
            .accessibilitySortPriority(1)
            .onChange(of: isVisible) { _, isVisible in
                if isVisible { AccessibilityNotification.Announcement(String(localized: "next_episode")).post() }
            }
        }
    }

    private func close() {
        pictureInPicture.stop()
        playback.stop()
    }

    // MARK: Controls

    private var areControlsVisible: Bool {
        guard !manager.asksForMobileData, manager.phase != .failed else { return false }
        return showsControls || needsControls
    }

    /// VoiceOver could not reach the buttons if they disappeared.
    private var needsControls: Bool { isVoiceOverOn || isSwitchControlOn }

    private struct HideTrigger: Equatable {
        let interactions: Int
        let areVisible: Bool
        let isLoading: Bool
        let isScrubbing: Bool
    }

    private var hideTrigger: HideTrigger {
        HideTrigger(
            interactions: interactions, areVisible: areControlsVisible,
            isLoading: manager.phase == .loading, isScrubbing: isScrubbing
        )
    }

    private func hideControlsLater() async {
        guard areControlsVisible, manager.phase == .ready, !isScrubbing else { return }
        try? await Task.sleep(for: .seconds(3))
        if !Task.isCancelled { showsControls = false }
    }

    /// One tap shows or hides the controls, two jump, pulling down closes the player and pinching fills the screen.
    private var touchArea: some View {
        GeometryReader { geometry in
            Color.clear
                .contentShape(.rect)
                .gesture(
                    SpatialTapGesture(count: 2)
                        .onEnded { tap in
                            interactions += 1
                            doubleTaps += 1
                            tap.location.x < geometry.size.width / 2 ? manager.skipBackward() : manager.skipForward()
                        }
                        .exclusively(before: TapGesture().onEnded { showsControls.toggle() })
                )
                .simultaneousGesture(
                    DragGesture(minimumDistance: 24)
                        .updating($pulledDown) { drag, pulledDown, _ in
                            pulledDown = isDownwards(drag) ? drag.translation.height : 0
                        }
                        .onEnded { drag in
                            if isDownwards(drag), drag.predictedEndTranslation.height > geometry.size.height / 2 { close() }
                        }
                )
        }
        .simultaneousGesture(MagnifyGesture().onEnded { fillsScreen = $0.magnification > 1 })
        .accessibilityHidden(true)
        .sensoryFeedback(.impact(weight: .light), trigger: doubleTaps)
        .sensoryFeedback(.impact, trigger: fillsScreen)
    }

    private func isDownwards(_ drag: DragGesture.Value) -> Bool {
        drag.translation.height > abs(drag.translation.width)
    }
}

/// At the lower edge of the picture. While the controls are visible above these, and in landscape above the buttons in the middle.
private struct SubtitleText: View {
    private static let controlsHeight: CGFloat = 130
    private static let topRowHeight: CGFloat = 72

    @ObservedObject var languages: PlayerLanguages
    let videoSize: CGSize
    let isAboveControls: Bool

    var body: some View {
        GeometryReader { geometry in
            let isAtTop = isAboveControls && geometry.size.height < 500
            text
                .padding(.bottom, max(spaceBelowPicture(geometry) + 20, isAboveControls ? Self.controlsHeight : 0))
                .opacity(isAtTop ? 0 : 1)
                .overlay(alignment: .top) { if isAtTop { text.fixedSize(horizontal: false, vertical: true).padding(.top, Self.topRowHeight) } }
        }
    }

    /// In portrait the picture ends far above the lower edge of the screen.
    private func spaceBelowPicture(_ geometry: GeometryProxy) -> CGFloat {
        guard videoSize.width > 0 else { return 0 }
        let insets = geometry.safeAreaInsets
        let screen = CGRect(
            x: 0, y: 0, width: geometry.size.width + insets.leading + insets.trailing,
            height: geometry.size.height + insets.top + insets.bottom
        )
        return max(0, screen.maxY - AVMakeRect(aspectRatio: videoSize, insideRect: screen).maxY - insets.bottom)
    }

    @ViewBuilder
    private var text: some View {
        if let text = languages.subtitleText {
            // As large as the user wants all subtitles, see the accessibility settings of the system
            let size = 20 * MACaptionAppearanceGetRelativeCharacterSize(.user, nil)
            Text(text)
                .font(.system(size: size, weight: .medium))
                .multilineTextAlignment(.center)
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(.black.opacity(0.65), in: .rect(cornerRadius: 6))
                .frame(maxWidth: 640)
                .padding(.horizontal, 40)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .allowsHitTesting(false)
                .accessibilityIdentifier("player-subtitles")
        }
    }
}

/// Shows the picture of the player.
private struct PlayerLayerView: UIViewRepresentable {
    final class LayerView: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }
    }

    let player: AVPlayer
    let pictureInPicture: PictureInPicture
    let fillsScreen: Bool

    func makeUIView(context: Context) -> LayerView {
        let view = LayerView()
        if let layer = view.layer as? AVPlayerLayer {
            layer.player = player
            pictureInPicture.attach(to: layer)
        }
        return view
    }

    func updateUIView(_ view: LayerView, context: Context) {
        (view.layer as? AVPlayerLayer)?.videoGravity = fillsScreen ? .resizeAspectFill : .resizeAspect
    }
}

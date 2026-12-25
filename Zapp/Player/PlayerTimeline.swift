import SwiftUI

/// "17:24" or "1:02:03".
func playerTime(_ seconds: TimeInterval) -> String {
    guard seconds.isFinite else { return "--:--" }
    let duration = Duration.seconds(Int(max(0, seconds)))
    return duration.formatted(.time(pattern: seconds >= 3600 ? .hourMinuteSecond : .minuteSecond(padMinuteToLength: 2)))
}

/// Where a tap on the track leads. Nil on the thumb itself, which would only move a little.
func tappedTime(at x: CGFloat, width: CGFloat, current: TimeInterval, range: ClosedRange<TimeInterval>) -> TimeInterval? {
    let thumb: CGFloat = 28
    let length = range.upperBound - range.lowerBound
    guard width > thumb, length > 0 else { return nil }
    let thumbCenter = thumb / 2 + (width - thumb) * (current - range.lowerBound) / length
    guard abs(x - thumbCenter) > thumb / 2 else { return nil }
    let share = min(max((x - thumb / 2) / (width - thumb), 0), 1)
    return range.lowerBound + length * share
}

/// Elapsed time, track and remaining time. Live streams show how far behind the viewer is.
struct PlayerTimeline: View {
    @ObservedObject var manager: VideoPlayerManager
    /// The controls have to stay as long as the finger is on the track.
    @Binding var isScrubbing: Bool
    /// Where the finger is.
    @State private var scrubTime: TimeInterval?
    @State private var trackWidth: CGFloat = 0

    private var time: TimeInterval { scrubTime ?? manager.currentTime }

    var body: some View {
        VStack(spacing: 2) {
            if let range = manager.seekRange { slider(range) }
            HStack {
                if let range = manager.seekRange {
                    let remaining = range.upperBound - time
                    if !manager.isLive {
                        timeText(playerTime(time)).accessibilityIdentifier("player-time")
                        Spacer()
                        timeText("-\(playerTime(remaining))")
                    } else if remaining > VideoPlayerManager.liveEdgeTolerance {
                        timeText("-\(playerTime(remaining))")
                    }
                }
                if manager.isLive {
                    Spacer()
                    liveMarker
                }
            }
            .frame(minHeight: 20)
        }
    }

    private func timeText(_ text: String) -> some View {
        Text(text).font(.barlow(.footnote)).monospacedDigit().accessibilityHidden(true)
    }

    private func slider(_ range: ClosedRange<TimeInterval>) -> some View {
        Slider(value: Binding(get: { min(max(time, range.lowerBound), range.upperBound) }, set: { scrubTime = $0 }), in: range) {
            Text("player_position")
        } onEditingChanged: { isEditing in
            isScrubbing = isEditing
            if !isEditing, let target = scrubTime {
                manager.seek(to: target)
                scrubTime = nil
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { trackWidth = $0 }
        .simultaneousGesture(SpatialTapGesture().onEnded { tap in
            if let target = tappedTime(at: tap.location.x, width: trackWidth, current: time, range: range) { manager.seek(to: target) }
        })
        // The finger reached one of the ends
        .sensoryFeedback(.impact(weight: .light), trigger: scrubTime) { _, new in new == range.lowerBound || new == range.upperBound }
        .accessibilityValue(playerTime(time - range.lowerBound))
        .accessibilityAdjustableAction { direction in
            if direction == .increment { manager.skipForward() } else { manager.skipBackward() }
        }
        .accessibilityIdentifier("player-track")
    }

    /// The dot is red at the live edge. Behind it, tapping jumps back to it.
    private var liveMarker: some View {
        Button(action: manager.seekToLiveEdge) {
            HStack(spacing: 7) {
                Circle().fill(manager.isAtLiveEdge ? Color.zappSignal : .white.opacity(0.5)).frame(width: 8, height: 8)
                Text("nav_live").font(.barlow(.footnote, .semibold))
            }
            // The text is lower than a finger needs
            .contentShape(Rectangle().inset(by: -12))
        }
        .buttonStyle(.plain)
        .allowsHitTesting(!manager.isAtLiveEdge)
        .accessibilityIdentifier("player-live")
    }
}

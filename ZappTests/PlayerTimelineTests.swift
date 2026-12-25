import Foundation
import Testing
@testable import Zapp

@MainActor
struct PlayerTimelineTests {
    private let player = VideoPlayerManager()

    @Test func skippingStaysInsideTheVideo() {
        let show = TestShow.make(id: UUID().uuidString)
        AppSettings.shared.skipLength = .thirty
        defer {
            AppSettings.shared.skipLength = .ten
            MediathekRepository.shared.removeContinueWatching(apiId: show.id)
        }
        player.source = .show(show)
        player.duration = 100

        player.currentTime = 25
        player.skipBackward()
        #expect(player.currentTime == 0)

        player.skipForward()
        #expect(player.currentTime == 30)

        player.currentTime = 95
        player.skipForward()
        #expect(player.currentTime == 100)
    }

    @Test func liveStreamsOnlySeekInTheirWindow() {
        player.source = .live(Channel(id: "test", name: "Test"))
        #expect(player.isLive && !player.canSeek && player.isAtLiveEdge)

        player.liveWindow = 1000...1600
        player.currentTime = 1005
        #expect(player.canSeek && !player.isAtLiveEdge)
        player.skipBackward()
        #expect(player.currentTime == 1000)
        player.isPlaying = true
        player.seekToLiveEdge()
        #expect(player.isAtLiveEdge)
    }

    @Test func aTapOnTheTrackJumpsThere() {
        let live = 1000.0...1600.0
        #expect(tappedTime(at: 164, width: 328, current: 0, range: 0...600) == 300)
        #expect(tappedTime(at: 164, width: 328, current: 1000, range: live) == 1300)
        #expect(tappedTime(at: 0, width: 328, current: 300, range: 0...600) == 0)
        #expect(tappedTime(at: 328, width: 328, current: 1000, range: live) == 1600)
        // The thumb itself, and a track that is not laid out yet
        #expect(tappedTime(at: 170, width: 328, current: 300, range: 0...600) == nil)
        #expect(tappedTime(at: 0, width: 0, current: 300, range: 0...600) == nil)
    }

    @Test(arguments: [(0, "00:00"), (1044, "17:24"), (3723, "1:02:03")] as [(TimeInterval, String)])
    func timesAreShort(seconds: TimeInterval, text: String) {
        #expect(playerTime(seconds) == text)
    }
}

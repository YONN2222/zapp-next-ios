import Foundation
import Testing
@testable import Zapp

extension PlayerTests {
    @MainActor
    struct NextEpisodeTests {
        private let player = VideoPlayerManager()

        /// Plays a video of 3 seconds to its end. Returns how often the next episode was prepared and started.
        private func playToTheEnd(isDeclined: Bool = false) async throws -> (prepared: Int, started: Int) {
            let file = try makeSilentFile(seconds: 3)
            let show = TestShow.make(id: UUID().uuidString)
            defer {
                player.close()
                MediathekRepository.shared.removeContinueWatching(apiId: show.id)
                try? FileManager.default.removeItem(at: file)
            }
            var counts = (prepared: 0, started: 0)
            player.open(.show(show, file: file))
            player.nextEpisode = NextEpisode(
                episode: Episode(item: CatalogItem(id: "2", source: .ard, kind: .video, title: "Folge 2")),
                prepare: { counts.prepared += 1 },
                play: { counts.started += 1 },
                isDeclined: isDeclined
            )
            for _ in 0..<100 where player.currentTime < 2.9 || player.isPlaying {
                try await Task.sleep(for: .milliseconds(100))
            }
            #expect(player.currentTime >= 2.9 && !player.isPlaying)
            return counts
        }

        @Test func startsAtTheEndAndIsPreparedOnce() async throws {
            #expect(try await playToTheEnd() == (1, 1))
        }

        @Test func startsNothingWhenSwitchedOffOrDeclined() async throws {
            #expect(try await playToTheEnd(isDeclined: true) == (0, 0))

            AppSettings.shared.playsNextEpisode = false
            defer { AppSettings.shared.playsNextEpisode = true }
            #expect(try await playToTheEnd() == (0, 0))
        }

        @Test func cardCountsTheLastSeconds() {
            player.source = .show(TestShow.make(id: UUID().uuidString))
            player.duration = 1000
            player.nextEpisode = NextEpisode(
                episode: Episode(item: CatalogItem(id: "2", source: .ard, kind: .video, title: "Folge 2")), prepare: {}, play: {}
            )

            player.currentTime = 979
            #expect(player.nextEpisodeCountdown == nil)
            player.currentTime = 987.5
            #expect(player.nextEpisodeCountdown == 13)
            player.nextEpisode?.isDeclined = true
            #expect(player.nextEpisodeCountdown == nil)
        }
    }
}

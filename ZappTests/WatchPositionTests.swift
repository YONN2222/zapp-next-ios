import AVFoundation
import Foundation
import Testing
import UIKit
@testable import Zapp

/// They share the sound of the device, and closing one player takes it away from the others.
@Suite(.serialized) enum PlayerTests {}

/// A silent file, so a test can really play something.
nonisolated func makeSilentFile(seconds: Double) throws -> URL {
    let url = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).caf")
    let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 8000, channels: 1))
    let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(8000 * seconds)))
    buffer.frameLength = buffer.frameCapacity
    try AVAudioFile(forWriting: url, settings: format.settings).write(from: buffer)
    return url
}

extension PlayerTests {
    /// Plays a silent file and looks into the library while it is still playing.
    @MainActor
    struct WatchPositionTests {
        private let player = VideoPlayerManager()
        private var store: MediathekRepository { .shared }

        private func position(of show: MediathekShow) -> TimeInterval? {
            store.startedShows.first { $0.apiId == show.id }?.playbackPosition
        }

        private func waitUntil(_ condition: () -> Bool) async throws {
            for _ in 0..<150 where !condition() {
                try await Task.sleep(for: .milliseconds(100))
            }
        }

        private var playedAddress: URL? {
            (player.player.currentItem?.asset as? AVURLAsset)?.url
        }

        @Test func positionIsSavedDuringPlaybackAndOnEveryStop() async throws {
            let file = try makeSilentFile(seconds: 60)
            let before = TestShow.make(id: UUID().uuidString)
            let show = TestShow.make(id: UUID().uuidString)
            defer {
                player.close()
                [before, show].forEach { store.removeContinueWatching(apiId: $0.id) }
                try? FileManager.default.removeItem(at: file)
            }
            try AVAudioSession.sharedInstance().setCategory(.soloAmbient)
            // Where the last video was stopped must not delay the first save of the next one
            player.open(.show(before, file: file))
            try await waitUntil { player.duration > 0 }
            player.seek(to: 7)
            player.open(.show(show, file: file))

            try await waitUntil { (position(of: show) ?? 0) >= 9 }
            // Otherwise the silent switch mutes videos
            #expect(AVAudioSession.sharedInstance().category == .playback)
            // Otherwise the music of another app goes on below the video
            #expect(!AVAudioSession.sharedInstance().categoryOptions.contains(.mixWithOthers))
            #expect((position(of: show) ?? 0) >= 9)

            player.seek(to: 30)
            #expect(position(of: show) == 30)

            store.removeContinueWatching(apiId: show.id)
            player.pause()
            #expect((position(of: show) ?? 0) > 0)

            store.removeContinueWatching(apiId: show.id)
            NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
            #expect((position(of: show) ?? 0) > 0)
        }

        @Test func onlyWhatWasReallyPlayedGetsIntoTheHistory() async throws {
            let file = try makeSilentFile(seconds: 100)
            let show = TestShow.make(id: UUID().uuidString)
            defer {
                player.close()
                store.removeContinueWatching(apiId: show.id)
                HistoryStore.shared.remove(Set(HistoryStore.shared.entries.filter { $0.showId == show.id }.map(\.id)))
                try? FileManager.default.removeItem(at: file)
            }
            player.open(.show(show, file: file))
            try await waitUntil { player.currentTime >= 1 }
            player.seek(to: 60)
            player.pause()
            #expect(!HistoryStore.shared.entries.contains { $0.showId == show.id })

            player.play()
            for _ in 0..<40 where player.currentTime < 92 { try await Task.sleep(for: .seconds(1)) }
            player.pause()
            let entry = HistoryStore.shared.entries.first { $0.showId == show.id }
            #expect((30..<40).contains(entry?.playedSeconds ?? 0))
        }

        @Test func changingTheProfileEndsTheVideoAndKeepsItsPositionInTheOldProfile() throws {
            let profiles = ProfileStore.shared
            let player = VideoPlayerManager.shared
            let old = profiles.active
            let show = TestShow.make(id: UUID().uuidString, address: "https://silent.test/video.mp4")
            let other = try #require(profiles.create(name: "Test", picture: "red"))
            defer {
                profiles.activate(old.id)
                profiles.delete(other.id)
                store.removeContinueWatching(apiId: show.id)
            }
            player.open(.show(show))
            player.duration = 100
            player.currentTime = 42

            profiles.activate(other.id)

            #expect(player.source == nil)
            #expect(position(of: show) == nil)
            profiles.activate(old.id)
            #expect(position(of: show) == 42)
        }

        /// The rows of the home page only know the episode, not its series.
        @Test func episodeKeepsItsSeriesWhenPlayedFromHome() {
            var episode = TestShow.make(id: UUID().uuidString)
            defer { store.removeContinueWatching(apiId: episode.id) }
            let fromHome = episode
            episode.seriesId = "ard:serie"
            episode.seasonTitle = "Staffel 1"

            store.savePlaybackPosition(show: episode, position: 10, duration: 100)
            store.savePlaybackPosition(show: fromHome, position: 20, duration: 100)

            let saved = store.startedShows.first { $0.apiId == episode.id }
            #expect(saved?.playbackPosition == 20)
            #expect(saved?.show.seriesId == "ard:serie")
            #expect(saved?.show.seasonTitle == "Staffel 1")
        }

        @Test func reloadRightAfterTheStartDoesNotJumpToAnOldPosition() {
            defer { player.close() }
            player.currentTime = 5000

            player.close()
            player.open(.show(TestShow.make(id: UUID().uuidString, address: "https://silent.test/video.mp4")))
            player.loadingFailed(nil)

            #expect(player.currentTime == 0)
        }

        @Test func failureBeforeTheFirstPictureKeepsThePositionAndGoesOnPlaying() async throws {
            // Reserved for documentation, nobody answers. An unknown name would fail again at once
            let show = TestShow.make(id: UUID().uuidString, address: "https://192.0.2.1/video.mp4")
            defer {
                player.close()
                store.removeContinueWatching(apiId: show.id)
            }
            store.savePlaybackPosition(show: show, position: 600, duration: 5000)

            player.open(.show(show))
            #expect(player.currentTime == 596)
            player.loadingFailed(nil)
            #expect(player.player.currentItem == nil)

            try await waitUntil { player.player.currentItem != nil }
            #expect(player.phase == .loading && player.isPlaying)
            #expect(player.currentTime == 596)
        }

        @Test func viewerHearsOfAFailureAfterSeveralAttemptsAndCanTryAgain() async throws {
            defer { player.close() }
            player.open(.show(TestShow.make(id: UUID().uuidString, address: "https://silent.test/video.mp4")))
            player.currentTime = 300

            try await waitUntil { player.phase == .failed }
            #expect(player.phase == .failed && !player.isPlaying)

            player.retry()
            #expect(player.phase == .loading && player.isPlaying)
            #expect(player.currentTime == 300)
        }

        @Test func aVideoGoesOnWhenTheConnectionIsBack() async throws {
            var isConnected = false
            player.hasConnection = { isConnected }
            defer { player.close() }
            player.open(.show(TestShow.make(id: UUID().uuidString, address: "https://silent.test/video.mp4")))
            player.currentTime = 300
            try await waitUntil { player.phase == .failed }
            player.connectionChanged()
            #expect(player.phase == .failed)

            isConnected = true
            player.connectionChanged()
            #expect(player.phase == .loading && player.isPlaying)
            #expect(player.currentTime == 300)

            // This time the connection is not the reason
            try await waitUntil { player.phase == .failed }
            player.connectionChanged()
            #expect(player.phase == .failed && !player.isPlaying)
        }

        @Test func anotherShowDoesNotInheritThePosition() {
            defer { player.close() }
            player.open(.show(TestShow.make(id: "a", address: "https://silent.test/a.mp4")))
            player.currentTime = 500

            player.open(.show(TestShow.make(id: "b", address: "https://silent.test/b.mp4")))

            #expect(player.currentTime == 0)
        }

        @Test func oldPositionNeverLandsOnTheNextShow() async throws {
            let file = try makeSilentFile(seconds: 60)
            let first = TestShow.make(id: UUID().uuidString)
            let second = TestShow.make(id: UUID().uuidString)
            defer {
                player.close()
                [first, second].forEach { store.removeContinueWatching(apiId: $0.id) }
                try? FileManager.default.removeItem(at: file)
            }
            player.open(.show(first, file: file))
            try await waitUntil { player.duration > 0 }
            player.seek(to: 40)

            player.open(.show(second, file: file))

            #expect(position(of: first) == 40)
            #expect(position(of: second) == nil)
        }

        @Test func anotherQualityContinuesAtTheSamePositionAndStaysPaused() {
            defer { player.close() }
            var show = TestShow.make(id: UUID().uuidString, address: "https://silent.test/medium.mp4")
            show.url_video_low = "https://silent.test/low.mp4"
            player.open(.show(show))
            player.pause()
            player.currentTime = 300

            player.changeQuality(.low)

            #expect(playedAddress?.lastPathComponent == "low.mp4")
            #expect(player.currentTime == 300)
            #expect(!player.isPlaying && player.player.rate == 0)
        }

        /// The small window has a button of its own, and calls interrupt every player.
        @Test func pausesFromOutsideAreNoticed() async throws {
            let file = try makeSilentFile(seconds: 60)
            let show = TestShow.make(id: UUID().uuidString)
            defer {
                player.close()
                store.removeContinueWatching(apiId: show.id)
                try? FileManager.default.removeItem(at: file)
            }
            player.open(.show(show, file: file))
            try await waitUntil { player.currentTime > 0 }

            player.player.pause()
            try await waitUntil { !player.isPlaying }
            #expect(!player.isPlaying)

            // Was paused before the call, so it stays paused
            interrupt(.began)
            interrupt(.ended)
            try await Task.sleep(for: .milliseconds(300))
            #expect(!player.isPlaying)

            player.play()
            interrupt(.began)
            try await waitUntil { !player.isPlaying }
            #expect(!player.isPlaying)
            interrupt(.ended)
            try await waitUntil { player.isPlaying }
            #expect(player.isPlaying)
        }

        private func interrupt(_ type: AVAudioSession.InterruptionType) {
            NotificationCenter.default.post(name: AVAudioSession.interruptionNotification, object: nil, userInfo: [
                AVAudioSessionInterruptionTypeKey: type.rawValue,
                AVAudioSessionInterruptionOptionKey: AVAudioSession.InterruptionOptions.shouldResume.rawValue
            ])
        }

        @Test func playingAgainAfterTheEndStartsAtTheBeginning() async throws {
            let file = try makeSilentFile(seconds: 2)
            let show = TestShow.make(id: UUID().uuidString)
            defer {
                player.close()
                store.removeContinueWatching(apiId: show.id)
                try? FileManager.default.removeItem(at: file)
            }
            player.open(.show(show, file: file))
            try await waitUntil { player.currentTime > 1.5 && !player.isPlaying }
            #expect(!player.isPlaying)

            player.play()
            #expect(player.currentTime == 0)
        }
    }
}

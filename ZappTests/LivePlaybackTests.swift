import CoreMedia
import Foundation
import Testing
import UIKit
@testable import Zapp

extension PlayerTests {
    /// Plays real videos from the internet in the player of the app. Only runs with ZAPP_LIVE_TESTS=1,
    /// because it fails when a broadcaster changes something or is not reachable.
    @MainActor
    @Suite(.enabled(if: ProcessInfo.processInfo.environment["ZAPP_LIVE_TESTS"] == "1"))
    struct LivePlaybackTests {
        private let catalog = CatalogRepository(sources: Broadcaster.allCases.map(\.catalogSource))
        private let player = VideoPlayerManager.shared

        private func waitUntil(_ condition: () -> Bool) async throws {
            for _ in 0..<1500 where !condition() { try await Task.sleep(for: .milliseconds(20)) }
            #expect(condition(), "\(String(describing: player.source?.title)) \(player.phase) at \(player.currentTime)")
        }

        /// Does what the close button does. Playback must not come back while the screen rotates.
        private func close(_ playback: PlaybackStarter) async throws {
            let show = player.source?.show
            playback.stop()
            try await Task.sleep(for: .seconds(3))
            #expect(player.phase == .closed && player.player.currentItem == nil)
            if let show { MediathekRepository.shared.removeContinueWatching(apiId: show.id) }
        }

        @Test(arguments: [Broadcaster.ard, .zdf, .arte])
        func firstEpisodeOfASeriesPlays(source: Broadcaster) async throws {
            let rows = try await catalog.loadPage(.series)
            let series = try #require(rows.flatMap(\.items).first { $0.source == source && $0.kind == .series })
            let start = try await catalog.loadStart(of: series, startedShows: [])
            let episode = try #require(start.nextEpisode)

            let playback = PlaybackStarter(catalog: catalog)
            playback.play(episode.item)

            try await waitUntil { player.currentTime > 2 && player.phase == .ready }
            #expect(player.source?.show?.id == episode.item.libraryId)
            #expect(player.duration > 0)
            try await close(playback)
        }

        @Test(arguments: [(Broadcaster.srf, "10vor10"), (.orf, "Österreich"), (.phoenix, "Österreich"), (.dw, "Deutschland")])
        func aFoundVideoPlays(source: Broadcaster, query: String) async throws {
            let found = try await catalog.search(query, at: source)
            print("FOUND \(source.rawValue): \(found.count) \(found.prefix(3).map(\.title))")
            let video = try #require(found.first { $0.kind == .video } ?? found.first)
            let playback = PlaybackStarter(catalog: catalog)
            playback.play(video)
            try await waitUntil { player.currentTime > 2 && player.phase == .ready }
            try await close(playback)
        }

        @Test func aChannelPlays() async throws {
            let channels = ChannelRepository(settings: .shared)
            await channels.refresh()
            let channel = try #require(channels.channels.first)
            let playback = PlaybackStarter(catalog: catalog)

            playback.play(channel)
            try await waitUntil { player.currentTime > 2 && player.phase == .ready }

            // Loading again must not lose how far the viewer is behind
            if let window = player.liveWindow, window.upperBound - window.lowerBound > 60 {
                player.seek(to: window.upperBound - 45)
                player.loadingFailed(nil)
                try await waitUntil { player.phase == .ready && !player.isAtLiveEdge }
            }
            try await close(playback)
        }

        /// Prints how long the viewer waits for the first picture and after a jump back.
        @Test func waitingTimes() async throws {
            let playback = PlaybackStarter(catalog: catalog)
            let rows = try await catalog.loadPage(.films)
            for source in [Broadcaster.ard, .zdf, .arte] {
                let films = rows.flatMap(\.items).filter { $0.source == source && $0.kind == .video }.prefix(3)
                for film in films {
                    let start = ContinuousClock.now
                    playback.play(film)
                    try await waitUntil { player.player.timeControlStatus == .playing && player.currentTime > 0 }
                    print("TIME \(source.rawValue): first picture after \(ContinuousClock.now - start)")

                    try await waitUntil { player.currentTime > 14 }
                    let jump = ContinuousClock.now
                    player.skipBackward()
                    let target = player.currentTime
                    let loaded = player.player.currentItem?.loadedTimeRanges.map(\.timeRangeValue) ?? []
                    let isLoaded = loaded.contains { $0.start.seconds <= target && $0.end.seconds > target }
                    let ahead = Int((loaded.last?.end.seconds ?? 0) - target)
                    var showsRing = false
                    try await waitUntil {
                        showsRing = showsRing || player.phase == .loading
                        return player.currentTime > target + 0.05
                    }
                    print("TIME \(source.rawValue): 10 s back after \(ContinuousClock.now - jump), was loaded \(isLoaded), ring \(showsRing), \(ahead) s loaded")
                    try await close(playback)
                }
            }
        }
    }
}

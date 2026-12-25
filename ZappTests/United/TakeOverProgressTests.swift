import Foundation
import Testing
@testable import Zapp

@MainActor
struct TakeOverProgressTests {
    private let library: MediathekRepository
    private let ids = ["ard:1", "arte:1"]

    init() throws {
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        library = MediathekRepository(profileId: "test", storage: defaults, downloadStore: DownloadStore(defaults: defaults))
    }

    @Test func positionMovesToTheBroadcasterThatPlaysNow() {
        library.savePlaybackPosition(show: TestShow.make(id: "ard:other"), position: 5, duration: 100)
        library.savePlaybackPosition(show: TestShow.make(id: "ard:1"), position: 40, duration: 100)

        library.takeOverProgress(of: ids, for: TestShow.make(id: "arte:1"))

        #expect(library.playbackPosition(for: "arte:1") == 40)
        #expect(library.continueWatching.map(\.apiId).sorted() == ["ard:other", "arte:1"])
    }

    @Test func theLastPositionWinsAndOnlyOneEntryStays() {
        library.savePlaybackPosition(show: TestShow.make(id: "ard:1"), position: 80, duration: 100)
        library.savePlaybackPosition(show: TestShow.make(id: "arte:1"), position: 20, duration: 100)

        library.takeOverProgress(of: ids, for: TestShow.make(id: "arte:1"))

        #expect(library.playbackPosition(for: "arte:1") == 20)
        #expect(library.startedShows.map(\.apiId) == ["arte:1"])
    }

    @Test func nothingChangesForAVideoNobodyHasStarted() {
        library.takeOverProgress(of: ids, for: TestShow.make(id: "arte:1"))
        #expect(library.startedShows.isEmpty)
    }
}

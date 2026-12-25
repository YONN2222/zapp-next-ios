import Foundation
import Testing
@testable import Zapp

@MainActor
struct WidgetDataTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func started(_ id: String, age: Int? = nil) -> PersistedMediathekShow {
        var item = CatalogItem(id: id, source: .ard, kind: .video, title: id, durationSeconds: 6000)
        item.minimumAge = age
        var show = PersistedMediathekShow(show: MediathekShow(item: item))
        (show.playbackPosition, show.videoDuration) = (3000, 6000)
        return show
    }

    private func show(_ title: String, _ from: Double, _ to: Double) -> Broadcast {
        Broadcast(title: title, start: now + from * 60, end: now + to * 60)
    }

    @Test func firstShowsAndChannelsAreTaken() {
        let channels = ["das_erste", "zdf", "arte", "kika"].map { Channel(id: $0, name: $0.uppercased()) }
        let shows = ["das_erste": [show("alt", -60, 0), show("jetzt", -10, 20), show("dann", 20, 50)]]

        let data = WidgetUpdater.data(started: ["a", "b", "c"].map { started($0) }, channels: channels, shows: shows, isKids: false, now: now)

        #expect(data.started.map(\.id) == ["ard:a", "ard:b"])
        #expect(data.started.map(\.progress) == [0.5, 0.5])
        #expect(data.channels.map(\.id) == ["das_erste", "zdf", "arte"])
        #expect(data.channels[0].shows.map(\.title) == ["jetzt", "dann"])
        #expect(data.channels[0].show(at: now + 21 * 60)?.title == "dann")
        #expect(data.changes(from: now, until: now + 40 * 60) == [now, now + 20 * 60])
    }

    @Test func aChildSeesNothingForGrownUps() {
        let unknown = PersistedMediathekShow(show: TestShow.make(id: "from the classic search"))

        let data = WidgetUpdater.data(started: [started("krimi", age: 16), unknown, started("maus")], channels: [], shows: [:], isKids: true, now: now)

        #expect(data.started.map(\.id) == ["ard:maus"])
    }

    /// The covers of the next profile can take minutes, the titles of the one before must go at once.
    @Test func showsAreReplacedBeforeTheCoversAreThere() async throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        let before = WidgetUpdater.data(started: [started("krimi", age: 16)], channels: [], shows: [:], isKids: false, now: now)
        try before.write(to: folder, covers: [:])
        let profile = Profile(id: UUID().uuidString, name: "Mini", isKids: true)
        defer { ProfileStorage(profileId: profile.id).delete() }
        let session = ProfileSession(profile: profile, downloads: DownloadStore(defaults: UserDefaults(suiteName: UUID().uuidString)!))
        var show = started("maus").show
        show.imageUrl = "https://example.org/maus.jpg"
        session.library.savePlaybackPosition(show: show, position: 100, duration: 1000)

        var whileLoading: [String]?
        try await WidgetUpdater.write(session, to: folder) { _ in
            whileLoading = WidgetData.read(from: folder)?.started.map(\.id)
            return nil
        }

        #expect(whileLoading == ["ard:maus"])
    }

    @Test func dataIsReadAgainAndOldCoversGo() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        var data = WidgetUpdater.data(started: [started("a")], channels: [Channel(id: "arte", name: "ARTE")], shows: [:], isKids: false, now: now)
        data.started[0].cover = "cover0.jpg"

        try data.write(to: folder, covers: ["cover0.jpg": Data([1])])
        #expect(WidgetData.read(from: folder) == data)

        data.started = []
        try data.write(to: folder, covers: [:])
        #expect(WidgetData.read(from: folder)?.started.isEmpty == true)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["widgets.json"])
    }

    @Test func linksOfTheWidgetsOpenTheRightThing() throws {
        let id = "ard:Y3J+/=& Ä"
        #expect(AppTarget(url: try #require(AppTarget.link("started", id: id))) == .started(id))
        #expect(AppTarget(url: try #require(AppTarget.link("channel", id: "arte"))) == .channel("arte"))
    }
}

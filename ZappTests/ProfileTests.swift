import Foundation
import Testing
@testable import Zapp

@MainActor
struct ProfileTests {
    private let deviceName: String
    private let device: UserDefaults
    private let firstId = UUID().uuidString
    private let oldFolder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    private let series = CatalogItem(id: "serie", source: .ard, kind: .series, title: "Serie")

    init() throws {
        deviceName = UUID().uuidString
        device = try #require(UserDefaults(suiteName: deviceName))
    }

    private func makeStore(downloads: DownloadStore? = nil) -> ProfileStore {
        ProfileStore(
            device: device, downloads: downloads ?? DownloadStore(defaults: device), firstId: firstId, oldFolder: oldFolder,
            kidsPin: .inMemory()
        )
    }

    private func cleanUp(_ store: ProfileStore) {
        store.profiles.forEach { ProfileStorage(profileId: $0.id).delete() }
    }

    /// Otherwise what the sync brings would be written over by the profile the user has just opened.
    @Test func aProfileThatIsOpenedWhileSomebodyWorksWithItIsTheSame() throws {
        let store = makeStore()
        defer { cleanUp(store) }
        let other = try #require(store.create(name: "Lea", picture: "king"))
        let worked = store.session(of: other)
        let first = store.session

        #expect(store.activate(other.id))
        #expect(store.session === worked)
        #expect(store.session(of: store.profiles[0]) === first)
    }

    /// A list exactly as build 23 stored it. The size and other values are missing if they are unknown.
    private func oldList(_ ids: [String], status: String = "NONE", more: String = "") -> Data {
        let entries = ids.enumerated().map { index, id in
            """
            {"id": 7, "apiId": "\(id)", "show": {"id": "\(id)", "topic": "Thema", "title": "Alter Film", "channel": "ARD",
              "timestamp": 1, "duration": 600, "filmlisteTimestamp": 1, "url_video": "https://example.org/a.mp4"},
              "bookmarked": true, "bookmarkedAt": 750000000, "downloadStatus": "\(status)", "downloadProgress": 100,
              "downloadedBytes": 5, "playbackPosition": 60, "videoDuration": 600, "lastPlayedBackAt": \(750_000_000 + index), \(more)
              "createdAt": \(750_000_000 + index), "updatedAt": 750000000}
            """
        }
        return Data("[\(entries.joined(separator: ","))]".utf8)
    }

    @Test func dataOfTheBuildsWithoutProfilesBelongsToTheFirstProfile() throws {
        let video = URL.documentsDirectory.appending(path: "\(UUID().uuidString).mp4")
        try Data([1, 2, 3, 4, 5]).write(to: video)
        defer { try? FileManager.default.removeItem(at: video) }
        device.set(oldList(["first", "last"]), forKey: "bookmarks")
        device.set(oldList(["started"]), forKey: "continueWatching")
        let path = "\"downloadedVideoPath\": \"/var/mobile/Containers/Data/Application/OLD/Documents/\(video.lastPathComponent)\","
        device.set(oldList(["download"], status: "COMPLETED", more: path), forKey: "downloads")
        device.set(["arte", "zdf", "das_erste"], forKey: "channelOrdering.order")
        device.set(["zdf": "Mainz = Zwei"], forKey: "channelOrdering.customNames")
        device.set("Low", forKey: "streamQualityWifi")
        device.set(true, forKey: "downloadOverWifiOnly")
        device.set(true, forKey: "hasCompletedOnboarding")
        let searchFolder = oldFolder.appending(path: "SearchHistory")
        try FileManager.default.createDirectory(at: searchFolder, withIntermediateDirectories: true)
        try Data(#"["tatort", "krimi"]"#.utf8).write(to: searchFolder.appending(path: "history.json"))

        // The second one is the next start of the app
        for store in [makeStore(), makeStore()] {
            let session = store.session
            #expect(store.profiles.map(\.id) == [firstId])
            #expect(session.library.playbackPosition(for: "started") == 60)
            #expect(session.library.downloads.map(\.apiId) == ["download"])
            #expect(session.library.downloads.first?.isPlayable == true)
            #expect(session.savedItems.titles.map(\.id) == ["last", "first"])
            #expect(session.savedItems.titles.last?.savedAt == Date(timeIntervalSinceReferenceDate: 750_000_000))
            #expect(session.searches.entries == ["tatort", "krimi"])
            #expect(session.channels.channels.map(\.name).filter(["ARTE", "Mainz = Zwei", "Das Erste"].contains) == ["ARTE", "Mainz = Zwei", "Das Erste"])
            #expect(session.settings.streamQualityWifi == .low && session.settings.downloadOverWifiOnly)
            #expect(session.settings.hasCompletedOnboarding)
        }
        // Otherwise the lists would still be there after they were deleted, and in the backup of the system
        #expect(["bookmarks", "continueWatching", "channelOrdering.order"].allSatisfy { device.object(forKey: $0) == nil })
        cleanUp(makeStore())
    }

    /// Those of the builds without profiles stay in the list after they were cancelled, without a file.
    @Test func oldCancelledDownloadsAreForgotten() {
        device.set(oldList(["cancelled"]), forKey: "downloads")
        let store = makeStore()
        defer { cleanUp(store) }
        #expect(store.session.library.downloads.isEmpty)
    }

    /// Writes every key a session can write.
    private func fill(_ session: ProfileSession) {
        let show = TestShow.make(id: "secret")
        session.savedItems.toggle(show)
        session.library.savePlaybackPosition(show: show, position: 10, duration: 100)
        session.savedItems.toggle(series)
        session.searches.record("secret")
        session.ownRows.add(OwnRow.Search(query: "secret", limits: SearchLimits(), order: .newest), name: "")
        session.following.follow(series)
        session.reminders.toggle(ProgramReminder(channelId: "arte", channelName: "ARTE", title: "secret", start: .distantFuture))
        for second in 0..<40 {
            session.history.playing(show, position: 1, duration: 100, now: Date(timeIntervalSince1970: Double(second)))
        }
        session.history.save()
        session.settings.remembersHistory = true
        session.channels.rename("ndr_hh", to: "secret")
        SettingsPage.allCases.forEach(session.settings.reset)
        session.settings.lastDestination = .myList
        session.settings.channelsOff = KeySet(["secret"])
    }

    @Test func profilesNeverSeeDataOfEachOther() throws {
        let store = makeStore()
        let other = try #require(store.create(name: "Zwei", picture: store.nextPicture))
        defer { cleanUp(store) }

        fill(store.session)

        // Whatever is stored outside of the profile is seen by everybody, so only settings of the device may be there
        let shared = try #require(device.persistentDomain(forName: deviceName))
        #expect(Set(shared.keys) == [
            "profiles", "downloads",
            "general_bottomBar", "appearance_cardSize", "appearance_cardTitles",
            "mobileDataUse", "streamQualityWifi", "streamQualityCellular"
        ])
        // And nothing goes past the store into the settings of the app itself
        let appId = try #require(Bundle.main.bundleIdentifier)
        let app = UserDefaults.standard.persistentDomain(forName: appId) ?? [:]
        #expect(!app.values.contains { value in
            ((value as? Data).map { String(decoding: $0, as: UTF8.self) } ?? "\(value)").contains("secret")
        })
        let otherStorage = ProfileStorage(profileId: other.id)
        let session = ProfileSession(profile: other, downloads: DownloadStore(defaults: device))
        #expect(otherStorage.defaults.persistentDomain(forName: otherStorage.suite)?.isEmpty != false)
        #expect(try FileManager.default.contentsOfDirectory(atPath: otherStorage.folder.path).isEmpty)
        #expect(session.library.startedShows.isEmpty)
        #expect(session.history.entries.isEmpty && session.ownRows.rows.isEmpty)
        #expect(session.following.series.isEmpty && session.reminders.reminders.isEmpty)
        #expect(session.savedItems.titles.isEmpty && session.searches.entries.isEmpty)
        #expect(session.settings.channelsOff.keys.isEmpty && session.settings.lastDestination == .home)
        #expect(session.settings.liveNames.texts.isEmpty)
    }

    @Test(.enabled(if: BuildConfiguration.downloadsEnabled))
    func runningDownloadOfAnotherProfileIsOnlyJoined() {
        let downloads = DownloadStore.shared
        let before = downloads.downloads
        defer { downloads.saveDownloads(before) }
        let show = TestShow.make(id: UUID().uuidString)
        var download = PersistedMediathekShow(show: show)
        download.owners = ["other"]
        download.downloadStatus = .downloading
        download.downloadProgress = 42
        downloads.saveDownloads([download])
        let library = MediathekRepository(profileId: "own", storage: device, downloadStore: downloads)
        #expect(library.downloads.isEmpty)

        library.startDownload(show: show, quality: .high)
        #expect(library.downloads.map(\.downloadProgress) == [42])
        #expect(downloads.download(show.id)?.owners == ["other", "own"])

        library.deleteDownload(apiId: show.id)
        #expect(downloads.download(show.id)?.owners == ["other"])
    }

    @Test(.enabled(if: BuildConfiguration.downloadsEnabled))
    func deletingAProfileKeepsTheOthersAndSharedDownloads() throws {
        let downloads = DownloadStore.shared
        let before = downloads.downloads
        defer { downloads.saveDownloads(before) }
        downloads.saveDownloads([])
        let store = makeStore(downloads: downloads)
        let other = try #require(store.create(name: "Zwei", picture: store.nextPicture))
        defer { cleanUp(store) }
        let otherSaved = ProfileSession(profile: other, downloads: downloads).savedItems

        // Loaded by the other one first, the active one only joins and starts nothing
        let show = TestShow.make(id: UUID().uuidString)
        let file = URL.documentsDirectory.appending(path: "\(UUID().uuidString).mp4")
        try Data().write(to: file)
        var download = PersistedMediathekShow(show: show)
        download.owners = [other.id]
        download.downloadStatus = .completed
        download.downloadedVideoPath = file.path
        downloads.saveDownloads([download])
        otherSaved.toggle(show)
        #expect(store.session.library.downloads.isEmpty)
        store.session.library.startDownload(show: show, quality: .medium)
        store.session.savedItems.toggle(show)

        store.delete(other.id)

        #expect(store.profiles.map(\.id) == [firstId])
        #expect(store.session.savedItems.titles.count == 1)
        #expect(store.session.library.downloads.map(\.downloadStatus) == [.completed])
        #expect(FileManager.default.fileExists(atPath: file.path))
        #expect(ProfileSession(profile: other, downloads: downloads).savedItems.titles.isEmpty)

        store.session.library.deleteDownload(apiId: show.id)
        #expect(downloads.downloads.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: file.path))
        ProfileStorage(profileId: other.id).delete()
    }

    @Test func thereAreOneToSixProfilesWithShortNames() {
        let store = makeStore()
        defer { cleanUp(store) }
        store.delete(firstId)
        #expect(store.profiles.count == 1)
        #expect(store.create(name: "  ", picture: store.nextPicture) == nil)
        for _ in 0..<7 { store.create(name: " Ein viel zu langer Name für ein Profil", picture: store.nextPicture) }

        #expect(store.profiles.count == 6)
        #expect(store.profiles.last?.name == "Ein viel zu langer N")
        #expect(store.profiles.map(\.picture) == ["blue", "red", "green", "yellow", "turquoise", "orange"])
        #expect(makeStore().profiles == store.profiles)
    }
}

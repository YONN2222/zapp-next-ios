import Foundation
import Testing
@testable import Zapp

@MainActor
struct BackupTests {
    private let device = UserDefaults(suiteName: UUID().uuidString)!
    private let store: ProfileStore

    init() {
        store = ProfileStore(
            device: device, downloads: DownloadStore(defaults: device), firstId: UUID().uuidString,
            oldFolder: URL.temporaryDirectory.appending(path: UUID().uuidString), kidsPin: .inMemory()
        )
    }

    private func cleanUp() {
        store.profiles.forEach { ProfileStorage(profileId: $0.id).delete() }
    }

    private func example() throws -> BackupFile {
        try BackupFile(data: Fixture.data("backup"))
    }

    private func object(_ data: Data) throws -> NSDictionary {
        try #require(try JSONSerialization.jsonObject(with: data) as? NSDictionary)
    }

    @Test func importIntoAnEmptyAppAndExportGiveTheSameFile() throws {
        defer { cleanUp() }
        let file = try example()
        let changes = store.changes(by: file)
        #expect(changes.map(\.newSaved) == [3, 0])
        #expect(changes.map(\.newProgress) == [2, 0])
        #expect(changes.map(\.newHistory) == [1, 0])
        // Nobody gets a kids profile that can be left without a PIN
        #expect(throws: BackupImportError.needsPin) { try store.apply(changes, of: file) }
        #expect(store.profiles.count == 1)
        #expect(store.kidsPin.set("1234"))

        try store.apply(changes, of: file)

        #expect(store.profiles.map(\.name).suffix(2) == ["Lea", "Mini"])
        let lea = store.session(of: store.profiles[1])
        #expect(lea.settings.homeRows.hidden == ["crime"])
        #expect(lea.settings.searchMaxMinutes == 1)
        #expect(!lea.settings.showsHero)

        // The empty first profile is not part of the file
        let all = store.makeBackup(now: file.createdAt)
        let exported = BackupFile(createdAt: all.createdAt, device: all.device, profiles: Array(all.profiles.dropFirst()))
        #expect(try object(exported.data()) == object(Fixture.data("backup")))
        #expect(store.makeBackup(of: store.profiles[2].id).profiles.map(\.name) == ["Mini"])
    }

    @Test func sameNameIsMergedAndTheNewerProgressAndOwnSettingsWin() throws {
        defer { cleanUp() }
        let file = try example()
        let lea = try #require(store.create(name: "lea", picture: "red"))
        let session = store.session(of: lea)
        session.settings.showsHero = true
        var episode = try #require(file.profiles[0].progress.first?.show)
        episode.genre = nil
        // Now, so newer than the 600 seconds of the file
        session.library.savePlaybackPosition(show: episode, position: 900, duration: 5400)
        session.savedItems.toggle(TestShow.make(id: "own"))

        let change = try #require(store.changes(by: file).first)
        #expect(change.target?.id == lea.id)
        #expect(change.newProgress == 1)
        try store.apply([change], of: file)
        // The second time there is nothing new
        let again = try #require(store.changes(by: file).first)
        #expect(again.newSaved + again.newProgress + again.newHistory == 0)
        try store.apply([again], of: file)

        let merged = store.session(of: lea)
        #expect(store.profiles.count == 2)
        #expect(merged.library.playbackPosition(for: "ard:t1") == 900)
        #expect(merged.library.startedShows.map(\.apiId) == ["ard:t1", "x1"])
        #expect(merged.savedItems.titles.map(\.id) == ["own", "ard:tatort", "x1", "zdf:film"])
        #expect(merged.history.entries.count == 1)
        #expect(merged.ownRows.rows.map(\.name) == ["Lange Krimis"])
        #expect(merged.settings.showsHero)
        #expect(merged.settings.homeRows.hidden == ["crime"])
    }

    @Test func newerProgressOfTheFileReplacesTheOwnOne() throws {
        defer { cleanUp() }
        let file = try example()
        let progress = try #require(file.profiles[0].progress.first)
        let library = store.session.library
        library.add([BackupProgress(show: progress.show, position: 5, duration: 5400, playedAt: progress.playedAt - 60)])

        library.add([progress])

        #expect(library.playbackPosition(for: "ard:t1") == 600)
        #expect(library.startedShows.count == 1)
    }

    @Test func brokenNewerAndForeignFilesAreRefused() throws {
        defer { cleanUp() }
        let text = String(decoding: try Fixture.data("backup"), as: UTF8.self)
        func error(_ text: String) -> BackupFile.ReadError? {
            do {
                _ = try BackupFile(data: Data(text.utf8))
                return nil
            } catch {
                return error as? BackupFile.ReadError
            }
        }

        #expect(error(text) == nil)
        #expect(error(String(text.dropLast(20))) == .broken)
        #expect(error(text.replacing("\"position\": 600", with: "\"position\": \"x\"")) == .broken)
        #expect(error(text.replacing("zapp-backup", with: "other")) == .broken)
        #expect(error(text.replacing("\"version\": 1", with: "\"version\": 2")) == .newer)
        #expect(error("{\"format\": \"zapp-backup\", \"version\": 2, \"unknown\": []}") == .newer)
    }

    /// With settings that only Android has, and titles of a broadcaster that this app does not know.
    @Test func aFileOfAndroidIsImported() throws {
        defer { cleanUp() }
        let file = try BackupFile(data: Fixture.data("backup-android"))
        #expect(store.kidsPin.set("1234"))

        try store.apply(store.changes(by: file), of: file)

        let lea = store.session(of: try #require(store.profiles.first { $0.name == "Lea" }))
        #expect(lea.savedItems.titles.map(\.id) == ["ard:tatort", "x1", "zdf:film"])
        #expect(lea.collections.collections.first?.shows.map(\.id) == ["ard:tatort", "x1"])
        #expect(lea.following.series.map(\.id) == ["ard:tatort"])
        #expect(lea.library.startedShows.map(\.show.minimumAge) == [12, nil])
        #expect(lea.ownRows.rows.first?.search?.limits.minMinutes == 60)
        #expect(lea.settings.searchMaxMinutes == 1)
        // They come back when the profile returns to Android
        let settings = try #require(store.makeBackup().profiles.first { $0.name == "Lea" }).settings
        #expect(settings["player_locksLandscape"] == .flag(true))
        #expect(settings["player_zoom"] == .flag(true))
        #expect(settings["search_onlyWithSubtitles"] == .flag(true))
        lea.ownRows.rename(try #require(lea.ownRows.rows.first).id, to: "Umbenannt")
        let exported = try object(store.makeBackup(of: store.profiles.last { $0.name == "Lea" }?.id).data())
        let row = try #require(((exported["profiles"] as? [NSDictionary])?.first?["ownRows"] as? [NSDictionary])?.first)
        #expect(row["name"] as? String == "Umbenannt")
        #expect(row.value(forKeyPath: "search.limits.onlyWithSubtitles") as? Bool == true)
        #expect(row.value(forKeyPath: "search.limits.minMinutes") as? Int == 60)
    }

    @Test(arguments: ["1e300", "-1", "604801"])
    func impossibleNumbersAreLeftOut(number: String) throws {
        defer { cleanUp() }
        let text = String(decoding: try Fixture.data("backup"), as: UTF8.self)
            .replacing("\"position\": 600", with: "\"position\": \(number)")
            .replacing("\"playedSeconds\": 590.5", with: "\"playedSeconds\": \(number)")

        let profile = try BackupFile(data: Data(text.utf8)).profiles[0]

        #expect(profile.progress.map(\.show.id) == ["x1"])
        #expect(profile.history.isEmpty)
        #expect(profile.saved.count == 3)
    }

    /// An older version of the app took them from the file.
    @Test func impossibleNumbersInTheStorageDoNotCrashTheStart() throws {
        defer { cleanUp() }
        let file = try example().profiles[0]
        var entry = file.history[0]
        entry.playedSeconds = 1e300
        store.session.history.add([entry])
        store.session.library.add([BackupProgress(show: file.progress[0].show, position: 0, duration: 1e300, playedAt: .now)])

        let restarted = ProfileSession(profile: store.active, downloads: DownloadStore(defaults: device))

        #expect(restarted.history.entries.isEmpty)
        #expect(restarted.library.startedShows.isEmpty)
        var limits = SearchLimits(minMinutes: .max, maxMinutes: .min)
        #expect(limits.maxSeconds == 0)
        limits.maxMinutes = 90
        #expect(limits.maxSeconds == 5400)
        #expect(limits.minSeconds == 604_800)
    }

    @Test func anEntryThatIsTwiceInTheFileIsAddedOnce() throws {
        defer { cleanUp() }
        let file = try example().profiles[0]
        store.session.history.add(file.history + file.history)
        store.session.library.add(file.progress + file.progress)

        #expect(store.session.history.entries.count == 1)
        #expect(store.session.library.startedShows.count == 2)
    }

    @Test func unreadableDataIsKeptAsACopy() throws {
        defer { cleanUp() }
        device.set(Data("broken".utf8), forKey: "list")
        let list: [String]? = device.loadJSON(forKey: "list")
        #expect(list == nil)
        #expect(device.data(forKey: "list.unreadable") == Data("broken".utf8))

        let file = ProfileStorage(profileId: store.active.id).folder.appending(path: "history.json")
        try Data("broken".utf8).write(to: file)
        let session = ProfileSession(profile: store.active, downloads: DownloadStore(defaults: device))
        #expect(session.history.entries.isEmpty)
        #expect(try Data(contentsOf: file.appendingPathExtension("unreadable")) == Data("broken".utf8))
    }

    @Test func aKidsProfileGetsNothingOfTheClassicSearch() throws {
        defer { cleanUp() }
        let adult = try example().profiles[0]
        let classicRow = OwnRow(name: "Alles", search: .init(query: "krimi", limits: SearchLimits(), order: .newest, tab: nil))
        let kid = BackupProfile(
            name: "Mini", picture: "elf", isKids: true, settings: [:], ownRows: adult.ownRows + [classicRow], saved: adult.saved,
            progress: adult.progress, history: adult.history,
            collections: [ShowCollection(name: "Sammlung", shows: adult.saved)]
        )

        let read = try BackupFile(data: BackupFile(createdAt: .now, device: [:], profiles: [kid]).data()).profiles[0]

        #expect(!read.ownRows.contains(classicRow))
        #expect(read.saved.map(\.id) == ["ard:tatort", "zdf:film"])
        #expect(read.collections?.first?.shows.map(\.id) == ["ard:tatort", "zdf:film"])
        #expect(read.progress.map(\.show.id) == ["ard:t1"])
    }

    @Test func tooManyProfilesChangeNothing() throws {
        defer { cleanUp() }
        for number in 2...5 { store.create(name: "\(number)", picture: "red") }
        let file = try example()

        #expect(throws: BackupImportError.tooManyProfiles) { try store.apply(store.changes(by: file), of: file) }

        #expect(store.profiles.count == 5)
        #expect(device.object(forKey: "appearance_cardSize") == nil)
    }

    /// Only Android has this setting, but its value must survive the way through this app.
    @Test func theGlassOfAndroidStaysInTheBackup() throws {
        defer { cleanUp() }
        let file = BackupFile(createdAt: .now, device: ["appearance_glass": .text("solid")], profiles: try [example().profiles[0]])

        try store.apply(store.changes(by: file), of: file)
        store.session.settings.reset(.appearance)

        #expect(store.makeBackup().device["appearance_glass"] == .text("solid"))
    }

    @Test func unknownFieldsAreIgnored() throws {
        defer { cleanUp() }
        let text = String(decoding: try Fixture.data("backup"), as: UTF8.self)
        let extended = text.replacing("\"format\":", with: "\"future\": [1], \"format\":").replacing("\"topic\":", with: "\"mood\": {\"a\": 1}, \"topic\":")
        #expect(extended.contains("future") && extended.contains("mood"))

        #expect(try object(BackupFile(data: Data(extended.utf8)).data()) == object(example().data()))
    }

    /// A file must not be able to write into the rest of the storage.
    @Test func onlySettingsAreTakenFromTheFile() throws {
        defer { cleanUp() }
        let foreign: [String: SettingValue] = ["profiles": .text("x"), "savedTitles": .text("x"), "hasCompletedOnboarding": .flag(true)]
        let profile = BackupProfile(name: "Lea", picture: "unknown", isKids: false, settings: foreign, ownRows: [], saved: [], progress: [], history: [])
        let file = BackupFile(createdAt: .now, device: foreign, profiles: [profile])

        try store.apply(store.changes(by: file), of: file)

        let lea = try #require(store.profiles.last)
        #expect(lea.picture == "red")
        #expect(store.session(of: lea).defaults.object(forKey: "profiles") == nil)
        #expect(store.session(of: lea).defaults.string(forKey: "savedTitles") == nil)
        #expect(device.object(forKey: "hasCompletedOnboarding") == nil)
    }
}

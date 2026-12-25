import Foundation
import Testing
@testable import Zapp

@MainActor
struct PlaybackStarterTests {
    private let series = CatalogItem(id: "serie", source: .ard, kind: .series, title: "Serie")

    private func starter(_ seasons: [Season]) -> PlaybackStarter {
        let source = FakeCatalogSource(.ard)
        source.seasons = seasons
        return PlaybackStarter(catalog: CatalogRepository(sources: [source]))
    }

    @Test func seriesPlaysItsNextEpisode() async throws {
        let episode = CatalogItem(id: UUID().uuidString, source: .ard, kind: .video, title: "Folge 1")
        let starter = starter([Season(title: "Staffel 1", page: EpisodePage(episodes: [Episode(item: episode, number: 1)]))])

        #expect(try await starter.video(for: series).id == episode.id)
    }

    @Test func seriesWithoutEpisodesHasNothingToPlay() async {
        await #expect(throws: CatalogError.noEpisodes) { try await starter([]).video(for: series) }
    }

    @Test(arguments: [CatalogItemKind.video, .series])
    func aRestingBroadcasterIsNamed(kind: CatalogItemKind) async throws {
        let source = FakeCatalogSource(.zdf, error: HTTPClient.StatusError(statusCode: 429))
        let starter = PlaybackStarter(catalog: CatalogRepository(sources: [source]))

        starter.play(CatalogItem(id: UUID().uuidString, source: .zdf, kind: kind, title: "Titel"))
        for _ in 0..<50 where starter.isLoading { try await Task.sleep(for: .milliseconds(50)) }

        #expect(starter.error as? CatalogError == .resting(.zdf))
        #expect(playbackErrorText(CatalogError.resting(.zdf)).hasPrefix("ZDF "))
        // Asked once and not again by itself
        #expect(source.videoRequests + source.seriesRequests == 1)
    }

    /// A video that is still loading must not open in the next profile, for example one of a child.
    @Test func anotherProfileEndsWhatIsLoading() async throws {
        let device = UserDefaults(suiteName: UUID().uuidString)!
        let store = ProfileStore(
            device: device, downloads: DownloadStore(defaults: device), firstId: UUID().uuidString,
            oldFolder: URL.temporaryDirectory.appending(path: UUID().uuidString), kidsPin: .inMemory()
        )
        defer { store.profiles.forEach { ProfileStorage(profileId: $0.id).delete() } }
        let first = store.active
        let other = try #require(store.create(name: "Zwei", picture: "red"))
        let starter = starter([])
        var profileAtTheEnd: Profile?
        store.onLeave = {
            starter.stop()
            profileAtTheEnd = store.active
        }

        starter.play(CatalogItem(id: UUID().uuidString, source: .ard, kind: .video, title: "Film"))
        #expect(starter.isLoading)
        store.activate(other.id)

        #expect(profileAtTheEnd == first)
        #expect(!starter.isLoading)
        try await Task.sleep(for: .milliseconds(200))
        #expect(VideoPlayerManager.shared.source == nil)
    }

    @Test func onlyAFinishedDownloadWithItsFileIsPlayedOffline() throws {
        let store = DownloadStore.shared
        let before = store.downloads
        defer { store.saveDownloads(before) }
        let id = "ard:\(UUID().uuidString)"
        let file = URL.documentsDirectory.appending(path: "\(UUID().uuidString).mp4")
        var download = PersistedMediathekShow(show: TestShow.make(id: id))
        download.owners = [ProfileStore.shared.active.id]
        download.downloadedVideoPath = file.path
        download.downloadStatus = .downloading

        store.saveDownloads(before + [download])
        #expect(starter([]).download(of: id) == nil)

        download.downloadStatus = .completed
        store.saveDownloads(before + [download])
        #expect(starter([]).download(of: id) == nil)

        try Data().write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        #expect(starter([]).download(of: id)?.localVideoURL == file)
    }
}

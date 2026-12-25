import AVFoundation
import Foundation
import Testing
@testable import Zapp

@MainActor
struct PlayerLanguagesTests {
    private let settings: AppSettings

    init() throws {
        settings = AppSettings(profile: try #require(UserDefaults(suiteName: UUID().uuidString)))
        settings.preferredSubtitles = .always
    }

    private func show(_ id: String) throws -> MediathekShow {
        let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try "WEBVTT".write(to: file, atomically: true, encoding: .utf8)
        var show = TestShow.make(id: id)
        show.versions = [VideoVersion(label: "Deutsch", language: "de"), VideoVersion(label: "Französisch", language: "fr")]
        show.subtitles = [VideoSubtitle(label: "Deutsch", url: file)]
        return show
    }

    /// As the player does it.
    private func open(_ show: MediathekShow, in languages: PlayerLanguages) async throws {
        languages.forgetChoice(unlessFor: show.id)
        languages.reset(for: show)
        languages.prepare(AVPlayerItem(url: URL.temporaryDirectory.appending(path: "missing.mp4")))
        try await Task.sleep(for: .milliseconds(500))
    }

    @Test func theChoiceBelongsToTheVideo() async throws {
        let languages = PlayerLanguages(settings: settings)
        let film = try show("film")
        try await open(film, in: languages)
        #expect(languages.pickedVersion == nil && languages.selectedSubtitle?.label == "Deutsch")

        languages.select(.version(film.versions[1]))
        languages.select(nil)
        // Another quality loads the video again
        languages.prepare(AVPlayerItem(url: URL.temporaryDirectory.appending(path: "other.mp4")))
        try await Task.sleep(for: .milliseconds(500))
        #expect(languages.selectedSubtitle == nil)

        // Closed and opened again
        languages.reset(for: nil)
        try await open(film, in: languages)
        #expect(languages.pickedVersion?.label == "Französisch" && languages.selectedSubtitle == nil)

        try await open(try show("other"), in: languages)
        #expect(languages.pickedVersion == nil && languages.selectedSubtitle?.label == "Deutsch")
        try await open(film, in: languages)
        #expect(languages.pickedVersion == nil && languages.selectedSubtitle?.label == "Deutsch")
    }
}

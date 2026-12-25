import Testing
@testable import Zapp

struct VideoVersionFinderTests {
    private func show(_ title: String, channel: String = "ZDF", website: String = "https://zdf.de/a", duration: Int = 100) -> MediathekShow {
        MediathekShow(
            id: title, topic: "", title: title, description: nil, channel: channel, timestamp: 0, size: 0,
            duration: duration, filmlisteTimestamp: 0, url_website: website, url_video: "https://zdf.de/\(title).mp4",
            url_video_low: nil, url_video_hd: nil
        )
    }

    /// "Magic Mike" as it was in the classic search in December 2026.
    @Test func versionsHaveTheSameTitleWithASuffix() {
        let shows = [
            show("Magic Mike (Audiodeskription)"),
            show("Magic Mike (Englisch)", website: "https://zdf.de/other"),
            show("Magic Mike"),
            show("Magic Mike 2"),
            show("Magic Mike (Trailer)", website: "https://zdf.de/trailer", duration: 30),
            show("Magic Mike (Schweiz)", channel: "SRF")
        ]

        let versions = VideoVersionFinder.versions(of: show("Magic Mike (Englisch)"), in: shows)

        #expect(versions.map(\.url_video) == ["Magic Mike", "Magic Mike (Englisch)", "Magic Mike (Audiodeskription)"]
            .map { "https://zdf.de/\($0).mp4" })
        #expect(versions.dropFirst().map(\.label) == ["Englisch", "Audiodeskription"])
    }

    @Test(arguments: [
        ("Englisch", "eng", true), ("Originalversion", "ov", true), ("Deutsch", "deu", false),
        ("Englisch (Audiodeskription)", "eng", false), ("Englisch (OmU)", nil, true), ("Audiodeskription", nil, false)
    ] as [(String, String?, Bool)])
    func originalIsTheForeignVersionWithoutAdditions(label: String, language: String?, isOriginal: Bool) {
        #expect(VideoVersion(label: label, language: language).isOriginal == isOriginal)
    }

    @Test func numbersInTheTitleBelongToTheStandardVersion() {
        let shows = [show("Folge (S13/E13) (Audiodeskription)"), show("Folge (S13/E13)")]

        #expect(VideoVersionFinder.versions(of: shows[0], in: shows).count == 2)
    }
}

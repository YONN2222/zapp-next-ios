import AVFoundation
import SwiftUI
import Testing
@testable import Zapp

struct WebVTTTests {
    /// ARTE gives every speaker a colour, some lines come as several texts.
    @Test @MainActor func subtitlesOfAStreamKeepTheirColours() throws {
        let color = NSAttributedString.Key(kCMTextMarkupAttribute_ForegroundColorARGB as String)
        let line = NSMutableAttributedString(string: "Hallo ")
        line.append(NSAttributedString(string: "Maus", attributes: [color: [1.0, 1.0, 1.0, 0.0]]))

        let text = try #require(StreamSubtitles.joined([line, NSAttributedString(string: "Ja.")]))

        #expect(String(text.characters) == "Hallo Maus\nJa.")
        #expect(text.runs.compactMap(\.foregroundColor) == [Color(red: 1, green: 1, blue: 0)])
        #expect(StreamSubtitles.joined([]) == nil && StreamSubtitles.joined([NSAttributedString(string: "")]) == nil)
    }

    // Shapes of ARD (colours, settings, Windows lines) and ZDF (names, several empty lines)
    private let subtitles = WebVTT("""
    WEBVTT



    1
    00:00:18.320 --> 00:00:20.520 align:middle
    <c.textYellow>Anthony &amp; Anne</c>
    zweite Zeile

    sub2
    00:20.000 --> 01:00:01.000
    Später
    """.replacing("\n", with: "\r\n"))

    @Test func cuesAreReadWithoutMarkup() {
        #expect(subtitles.cues == [
            .init(start: 18.32, end: 20.52, text: "Anthony & Anne\nzweite Zeile"),
            .init(start: 20, end: 3601, text: "Später")
        ])
    }

    @Test func textBelongsToItsTime() {
        #expect(subtitles.text(at: 18) == nil)
        #expect(subtitles.text(at: 19) == "Anthony & Anne\nzweite Zeile")
        #expect(subtitles.text(at: 20.2) == "Anthony & Anne\nzweite Zeile\nSpäter")
        #expect(subtitles.text(at: 4000) == nil)
    }
}

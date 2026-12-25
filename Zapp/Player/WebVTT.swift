import Foundation

/// Subtitles from a WebVTT file. AVPlayer can only show subtitles that are part of the stream.
nonisolated struct WebVTT: Sendable {
    nonisolated struct Cue: Equatable, Sendable {
        let start: TimeInterval
        let end: TimeInterval
        let text: String
    }

    let cues: [Cue]

    init(_ file: String) {
        let blocks = file.replacing("\r\n", with: "\n").split(separator: "\n\n")
        cues = blocks.compactMap { block in
            let lines = block.split(separator: "\n")
            guard let timeLine = lines.firstIndex(where: { $0.contains("-->") }) else { return nil }

            // Settings like "align:middle" can follow after the end
            let times = lines[timeLine].split(separator: " ").compactMap(Self.seconds)
            let text = Self.plainText(lines[(timeLine + 1)...].joined(separator: "\n"))
            guard times.count == 2, !text.isEmpty else { return nil }
            return Cue(start: times[0], end: times[1], text: text)
        }
    }

    /// Leaves the main actor, films have more than a thousand lines.
    @concurrent
    static func load(from url: URL) async throws -> WebVTT {
        let (data, _) = try await URLSession.shared.data(from: url)
        return WebVTT(String(decoding: data, as: UTF8.self))
    }

    func text(at time: TimeInterval) -> String? {
        let texts = cues.filter { $0.start <= time && time < $0.end }.map(\.text)
        return texts.isEmpty ? nil : texts.joined(separator: "\n")
    }

    /// Reads "00:01:02.500" and "01:02.500".
    private static func seconds(_ time: Substring) -> TimeInterval? {
        let parts = time.split(separator: ":")
        let numbers = parts.compactMap { TimeInterval($0) }
        guard (2...3).contains(parts.count), numbers.count == parts.count else { return nil }
        return numbers.reduce(0) { $0 * 60 + $1 }
    }

    private static func plainText(_ text: String) -> String {
        text.replacing(#/<[^>]*>/#, with: "")
            .replacing("&nbsp;", with: " ")
            .replacing("&lt;", with: "<")
            .replacing("&gt;", with: ">")
            .replacing("&amp;", with: "&")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

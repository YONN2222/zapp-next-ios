import AVFoundation
import Combine
import SwiftUI

/// The subtitles inside of a stream. The system draws them where the broadcaster wants them, and there our controls
/// would cover them. So it hands over the text, and we show it like the one from files.
final class StreamSubtitles: NSObject, AVPlayerItemLegibleOutputPushDelegate {
    @Published private(set) var text: AttributedString?
    /// The small window and a television only show what the system draws.
    var isDrawnBySystem = false {
        didSet {
            output?.suppressesPlayerRendering = !isDrawnBySystem
            if isDrawnBySystem { text = nil }
        }
    }
    private var output: AVPlayerItemLegibleOutput?

    func attach(to item: AVPlayerItem) {
        text = nil
        let output = AVPlayerItemLegibleOutput()
        output.setDelegate(self, queue: .main)
        output.suppressesPlayerRendering = !isDrawnBySystem
        item.add(output)
        self.output = output
    }

    func legibleOutput(
        _ output: AVPlayerItemLegibleOutput, didOutputAttributedStrings strings: [NSAttributedString],
        nativeSampleBuffers nativeSamples: [Any], forItemTime itemTime: CMTime
    ) {
        guard output === self.output, !isDrawnBySystem else { return }
        text = Self.joined(strings)
    }

    /// After a jump nothing of before counts any more.
    func outputSequenceWasFlushed(_ output: AVPlayerItemOutput) {
        if output === self.output { text = nil }
    }

    /// Broadcasters give every speaker a colour, the size and the place are ours.
    static func joined(_ strings: [NSAttributedString]) -> AttributedString? {
        var joined = AttributedString()
        for string in strings where string.length > 0 {
            if !joined.characters.isEmpty { joined += AttributedString("\n") }
            string.enumerateAttributes(in: NSRange(location: 0, length: string.length)) { attributes, range, _ in
                var part = AttributedString(string.attributedSubstring(from: range).string)
                let colorKey = NSAttributedString.Key(kCMTextMarkupAttribute_ForegroundColorARGB as String)
                if let color = attributes[colorKey] as? [Double], color.count == 4 {
                    part.foregroundColor = Color(red: color[1], green: color[2], blue: color[3], opacity: color[0])
                }
                joined += part
            }
        }
        return joined.characters.isEmpty ? nil : joined
    }
}

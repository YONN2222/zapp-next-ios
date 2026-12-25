import Foundation

extension CatalogItem {
    /// Never only the channel, for example "Thriller-Serie, 1 Staffel, WDR".
    var facts: String {
        [factsWithoutChannel, channel ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    var factsWithoutChannel: String {
        [subtitle ?? kindTitle, length].compactMap { $0 }.joined(separator: ", ")
    }

    /// The line below a card, never empty. One word like "Film" says too little, so the length or the channel follows.
    var cardFacts: String {
        let subtitle = subtitle.flatMap { $0.isEmpty ? nil : $0 }
        if subtitle == nil, kind == .video, let length { return length }
        let text = subtitle ?? kindTitle ?? ""
        return text.contains(" ") ? text : [text, length ?? channel ?? source.name].joined(separator: ", ")
    }

    private var kindTitle: String? {
        switch kind {
        case .series: String(localized: "kind_series")
        case .video: String(localized: "kind_video")
        case .live: nil
        }
    }

    private var length: String? {
        seasonCount.map { String(localized: "\($0) seasons") }
            ?? durationSeconds.flatMap { $0 >= 60 ? String(localized: "\($0 / 60) minutes") : nil }
    }
}

extension String {
    /// For texts that are cut after a few lines, so none of these is empty.
    var withoutEmptyLines: String {
        split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: "\n")
    }
}

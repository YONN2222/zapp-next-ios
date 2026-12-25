import Foundation

nonisolated extension String {
    /// "Spezial: Alex und der Mondstaub" for "Die Sendung mit der Maus Spezial: Alex und der Mondstaub".
    /// Only for places that show the series too, long titles are cut off there before they differ.
    func withoutSeries(_ series: String?) -> String {
        let title = trimmingCharacters(in: .whitespaces)
        let name = series?.trimmingCharacters(in: .whitespaces) ?? ""
        guard !name.isEmpty, let found = title.range(of: name, options: [.anchored, .caseInsensitive]) else { return title }

        let rest = title[found.upperBound...]
        // "Bloodline" does not belong to "Blood"
        if let next = rest.first, next.isLetter || next.isNumber { return title }
        let ownTitle = rest.drop { " :-–—|·,".contains($0) }
        // "(1/4)" alone says too little
        guard let first = ownTitle.first, first != "(" else { return title }
        return first.uppercased() + ownTitle.dropFirst()
    }
}

nonisolated extension CatalogItem {
    /// For places that also show the subtitle, which is the series of an episode.
    var titleBesideSeries: String { title.withoutSeries(subtitle) }
}

nonisolated extension MediathekShow {
    /// For places that also show the topic.
    var titleBesideSeries: String { title.withoutSeries(topic) }
}

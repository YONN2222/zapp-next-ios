import Foundation

/// What both searches can narrow down by. No source means all, 0 minutes means no limit.
struct SearchLimits: Codable, Equatable {
    var sources: Set<String> = []
    var minMinutes = 0
    var maxMinutes = 0

    var isActive: Bool { self != SearchLimits() }
    var minSeconds: Int { Self.seconds(minMinutes) }
    var maxSeconds: Int { Self.seconds(maxMinutes) }

    /// A damaged backup can bring any number, so it is never multiplied unchecked.
    private static func seconds(_ minutes: Int) -> Int { min(max(minutes, 0), 7 * 24 * 60) * 60 }

    /// One part of the filter, with what is left when it is taken away.
    struct Part: Identifiable {
        let id: String
        let title: String
        let without: SearchLimits
    }

    var parts: [Part] {
        var parts = sources.sorted().map { source in
            var without = self
            without.sources.remove(source)
            return Part(id: source, title: Self.name(of: source), without: without)
        }
        if minMinutes > 0 {
            var without = self
            without.minMinutes = 0
            parts.append(Part(id: "min", title: String(localized: "filter_at_least \(minMinutes)"), without: without))
        }
        if maxMinutes > 0 {
            var without = self
            without.maxMinutes = 0
            parts.append(Part(id: "max", title: String(localized: "filter_at_most \(maxMinutes)"), without: without))
        }
        return parts
    }

    /// Sources are broadcasters in the catalog search and channel names in the classic one.
    static func name(of source: String) -> String {
        Broadcaster(rawValue: source)?.name ?? MediathekChannel.title(of: source)
    }

    /// Entries without a known length, like series, are never too short or too long.
    func contains(_ item: CatalogItem) -> Bool {
        guard sources.isEmpty || sources.contains(item.source.rawValue) else { return false }
        guard let seconds = item.durationSeconds else { return true }
        return seconds >= minSeconds && (maxSeconds == 0 || seconds <= maxSeconds)
    }
}

/// The filter of the running search. It starts with the standard filter of the settings and can be changed for this search.
struct ActiveLimits: Equatable {
    var current = SearchLimits()
    private var standard = SearchLimits()

    /// A new standard replaces what was chosen for this search.
    mutating func follow(_ newStandard: SearchLimits) {
        guard newStandard != standard else { return }
        standard = newStandard
        current = newStandard
    }

    mutating func restoreStandard() {
        current = standard
    }
}

extension AppSettings {
    var searchStandard: SearchLimits {
        get { SearchLimits(sources: searchSources.keys, minMinutes: searchMinMinutes, maxMinutes: searchMaxMinutes) }
        set {
            searchSources = KeySet(newValue.sources)
            searchMinMinutes = newValue.minMinutes
            searchMaxMinutes = newValue.maxMinutes
        }
    }

    var classicStandard: SearchLimits {
        get { SearchLimits(sources: classicChannels.keys, minMinutes: classicMinMinutes, maxMinutes: classicMaxMinutes) }
        set {
            classicChannels = KeySet(newValue.sources)
            classicMinMinutes = newValue.minMinutes
            classicMaxMinutes = newValue.maxMinutes
        }
    }
}

nonisolated extension Broadcaster {
    var name: String {
        self == .phoenix ? rawValue : rawValue.uppercased()
    }
}

extension SortOrder: Codable {
    var title: String {
        switch self {
        case .relevance: String(localized: "sort_relevance")
        case .newest: String(localized: "sort_newest")
        case .shortest: String(localized: "sort_shortest")
        case .longest: String(localized: "sort_longest")
        }
    }
}

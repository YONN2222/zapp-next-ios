import Foundation

/// Every broadcaster has its own idea of what fits, some also search their descriptions.
/// So the names decide first. Among equals the order of the broadcasters stays.
nonisolated enum SearchRelevance {
    static func sorted(_ items: [CatalogItem], query: String) -> [CatalogItem] {
        Dictionary(grouping: items) { rank(of: $0, query: query) }.sorted { $0.key < $1.key }.flatMap(\.value)
    }

    /// The best ones have the smallest number. The second line, often the name of the series, counts half a step less.
    static func rank(of item: CatalogItem, query: String) -> Int {
        min(rank(of: item.title, query: query) * 2, rank(of: item.subtitle ?? "", query: query) * 2 + 1)
    }

    private static func rank(of name: String, query: String) -> Int {
        let wanted = words(of: query), words = words(of: name)
        if words == wanted { return 0 }
        if words.starts(with: wanted) { return 1 }
        if wanted.allSatisfy(words.contains) { return 2 }
        if wanted.allSatisfy({ word in words.contains { $0.contains(word) } }) { return 3 }
        return 4
    }

    /// "Löwenzähne" and "lowenzahne" are the same for a search.
    private static func words(of text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .replacing("ß", with: "ss")
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
    }
}

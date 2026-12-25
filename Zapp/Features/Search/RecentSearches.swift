import SwiftUI

/// The last searches as a section of a list, to use again or remove by swiping.
struct RecentSearches: View {
    @Environment(\.pageMargin) private var pageMargin
    @EnvironmentObject private var searches: SearchHistoryStore
    let onPick: (String) -> Void

    var body: some View {
        if !searches.entries.isEmpty {
            Section {
                ForEach(searches.entries, id: \.self) { entry in
                    Button { onPick(entry) } label: {
                        Label(entry, systemImage: "clock.arrow.circlepath").lineLimit(2)
                    }
                    .accessibilityIdentifier("recent-search")
                }
                .onDelete { places in places.map { searches.entries[$0] }.forEach(searches.remove) }
                .pageRow(pageMargin)
            } header: {
                SearchHeading("recent_searches")
            }
        }
    }
}

struct SearchHeading: View {
    private let title: LocalizedStringKey

    init(_ title: LocalizedStringKey) {
        self.title = title
    }

    var body: some View {
        Text(title).font(.barlow(.title3)).foregroundStyle(.white).textCase(nil)
    }
}

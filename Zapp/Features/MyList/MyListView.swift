import SwiftUI

/// Started, saved and downloaded titles.
struct MyListView: View {
    @EnvironmentObject private var library: MediathekRepository
    @EnvironmentObject private var savedItems: SavedItemStore
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var collections: CollectionStore
    @Environment(\.pageMargin) private var pageMargin
    @Environment(\.cardSize) private var cardSize
    let onNavigate: (CatalogRoute) -> Void
    let onOpenSettings: () -> Void

    private var sections: [LibrarySection] {
        LibrarySection.allCases.filter { count(of: $0) > 0 }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if sections.isEmpty && collections.collections.isEmpty {
                    EmptyPage("my_list_empty", systemImage: "bookmark")
                }
                ForEach(sections.filter { $0 != .downloads }, id: \.self) { row(of: $0) }
                CollectionsRow(onNavigate: onNavigate)
                if sections.contains(.downloads) { row(of: .downloads) }
                VStack(spacing: 0) {
                    pageLink("history", "clock.arrow.circlepath", .history)
                    Divider().padding(.leading, pageMargin)
                    pageLink("statistics", "chart.bar", .statistics)
                }
                .padding(.top, Layout.rowTopSpacing)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, Layout.pageBottomSpacing)
        }
        .background(Color.zappBackground)
        .navigationTitle("nav_my_list")
        .toolbar {
            if !settings.isKids {
                Button("settings_title", systemImage: "gearshape", action: onOpenSettings).accessibilityIdentifier("open-settings")
            }
        }
    }

    private func row(of section: LibrarySection) -> some View {
        CardRow(
            title: String(localized: section.title),
            onShowAll: count(of: section) > 1 ? { onNavigate(.library(section)) } : nil
        ) {
            LibraryCards(section: section, cardWidth: LandscapeCardSize.width * cardSize.scale, onNavigate: onNavigate)
        }
    }

    private func pageLink(_ title: LocalizedStringKey, _ icon: String, _ route: CatalogRoute) -> some View {
        NavigationLink(value: route) {
            HStack {
                Label(title, systemImage: icon).font(.barlow(.headline))
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.secondary)
            }
            .padding(.horizontal, pageMargin)
            .frame(minHeight: 52)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("open-\(route == .history ? "history" : "statistics")")
    }

    private func count(of section: LibrarySection) -> Int {
        switch section {
        case .continueWatching: library.continueWatching.count
        case .saved: savedItems.titles.count
        case .downloads: library.downloads.count
        }
    }
}

/// Everything of one section.
struct LibrarySectionView: View {
    let section: LibrarySection
    let onNavigate: (CatalogRoute) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                CardGrid(isPoster: false) {
                    LibraryCards(section: section, onNavigate: onNavigate)
                }
            }
            .padding(.bottom, Layout.pageBottomSpacing)
        }
        .background(Color.zappBackground)
        .navigationTitle(Text(section.title))
    }
}

import SwiftUI

extension View {
    /// What both searches have: the field of the system, the filter and the way to the settings of this search.
    func searchTools(
        prompt: LocalizedStringKey, query: Binding<String>, limits: Binding<SearchLimits>, sources: [String],
        settingsPage: SettingsPage, onSubmit: @escaping () -> Void
    ) -> some View {
        modifier(SearchTools(
            prompt: prompt, query: query, limits: limits, sources: sources, settingsPage: settingsPage, onSubmit: onSubmit
        ))
    }
}

private struct SearchTools: ViewModifier {
    @EnvironmentObject private var navigator: Navigator
    @EnvironmentObject private var settings: AppSettings
    let prompt: LocalizedStringKey
    @Binding var query: String
    @Binding var limits: SearchLimits
    let sources: [String]
    let settingsPage: SettingsPage
    let onSubmit: () -> Void
    @State private var showsFilter = false

    func body(content: Content) -> some View {
        content
            .searchable(text: $query, prompt: Text(prompt))
            .autocorrectionDisabled()
            .onSubmit(of: .search, onSubmit)
            .toolbar {
                Button("mediathek_filter_open_accessibility", systemImage: "line.3.horizontal.decrease") { showsFilter = true }
                    .accessibilityIdentifier("open-filter")
                if !settings.isKids {
                    Button("customize", systemImage: "slider.horizontal.3") { navigator.openSettings(settingsPage) }
                        .accessibilityIdentifier("open-page-settings")
                }
            }
            .sheet(isPresented: $showsFilter) { FilterSheet(title: "mediathek_filter_title", limits: $limits, sources: sources) }
    }
}

/// The active filter above the results. A tap removes that part for this search.
struct ActiveFilter: View {
    @Environment(\.pageMargin) private var pageMargin
    @Binding var limits: SearchLimits

    var body: some View {
        if limits.isActive {
            ScrollView(.horizontal) {
                GlassGroup {
                    HStack(spacing: 8) {
                        ForEach(limits.parts) { part in
                            Button(part.title, systemImage: "xmark") { limits = part.without }
                                .chipButton()
                                .accessibilityHint(Text("filter_remove"))
                        }
                    }
                }
                .padding(.horizontal, pageMargin)
            }
            .scrollIndicators(.hidden)
            .sensoryFeedback(.selection, trigger: limits)
            .fullWidthRow()
        }
    }
}

extension View {
    /// A row of a list that reaches from edge to edge, for example with cards.
    func fullWidthRow() -> some View {
        listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0)).listRowSeparator(.hidden).listRowBackground(Color.clear)
    }

    /// A row of a list with the same edges as the pages with cards.
    func pageRow(_ pageMargin: CGFloat) -> some View {
        listRowInsets(EdgeInsets(top: 8, leading: pageMargin, bottom: 8, trailing: pageMargin)).listRowBackground(Color.clear)
    }
}

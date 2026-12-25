import SwiftUI

extension View {
    /// Counts the pages and asks once whether that is allowed. Without the build variables it does nothing.
    func usageNumbers(mayAsk: Bool, reporter: UsageReporter) -> some View {
        modifier(UsageNumbers(mayAsk: mayAsk, reporter: reporter))
    }
}

private struct UsageNumbers: ViewModifier {
    @EnvironmentObject private var navigator: Navigator
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.scenePhase) private var scenePhase
    @State private var isAsking = false
    @State private var countedPage: UsagePage?
    let mayAsk: Bool
    let reporter: UsageReporter

    private var page: UsagePage {
        if navigator.showsSettings { return .settings }
        switch navigator.paths[navigator.selection]?.last {
        case .category: return .category
        case .allItems, .genre: return .grid
        case .details, .show: return .details
        case .library, .collection, .history, .statistics: return .myList
        case .program: return .live
        case .wholeMediathek: return .classic
        case nil: break
        }
        switch navigator.selection {
        case .home: return .home
        case .live: return .live
        case .search: return settings.classicMode ? .classic : .search
        case .myList: return .myList
        }
    }

    func body(content: Content) -> some View {
        content
            .titledSheet("usage_question", isPresented: $isAsking) {
                UsageQuestion { isAllowed in
                    settings.usageConsent = isAllowed ? .allowed : .denied
                    isAsking = false
                    reporter.record(.appStart)
                }
            }
            .onChange(of: page, initial: true) { _, page in
                // `initial` also runs when the player closes, that opens no page
                guard page != countedPage else { return }
                countedPage = page
                reporter.record(.page(page))
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .background { reporter.send() }
            }
            .onChange(of: settings.usageConsent) { _, consent in
                if consent != .allowed { reporter.stop() }
            }
            .onChange(of: mayAsk, initial: true) { ask() }
    }

    private func ask() {
        guard mayAsk, let consent = settings.usageConsent.whileAsking, reporter.mayAskNow() else { return }
        settings.usageConsent = consent
        isAsking = true
    }
}

/// Both answers look the same, so none of them is favoured.
struct UsageQuestion: View {
    let onAnswer: (Bool) -> Void
    @State private var showsList = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PanelText(String(localized: "usage_question_text"))
            if showsList {
                PanelText(String(localized: "usage_list"))
            } else {
                Button {
                    showsList = true
                } label: {
                    HStack(spacing: 4) {
                        Text("usage_what_is_sent").font(.barlow(.headline))
                        Image(systemName: "chevron.down")
                    }
                    .frame(minHeight: 44)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            Button("usage_allow") { onAnswer(true) }
                .sideButton()
                .accessibilityIdentifier("usage-allow")
            Button("usage_deny") { onAnswer(false) }
                .sideButton()
                .accessibilityIdentifier("usage-deny")
        }
    }
}

/// The switch with the list of what is sent.
struct UsageSettings: View {
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        if UsageReporter.shared.isAvailable {
            Section {
                Toggle("usage_numbers", isOn: Binding(
                    get: { settings.usageConsent == .allowed },
                    set: { settings.usageConsent = $0 ? .allowed : .denied }
                ))
                .accessibilityIdentifier("usage-switch")
            } footer: {
                Text("usage_list").font(.barlow(.footnote))
            }
        }
    }
}

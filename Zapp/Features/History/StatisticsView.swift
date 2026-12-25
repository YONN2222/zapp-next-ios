import SwiftUI

/// How much and what the profile has watched. Only from the history on this device.
struct StatisticsView: View {
    @Environment(\.pageMargin) private var pageMargin
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        let numbers = WatchStatistics(entries: history.entries)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                    tile("this_week", numbers.secondsThisWeek.watchedTime)
                    tile("this_month", numbers.secondsThisMonth.watchedTime)
                    tile("this_year", numbers.secondsThisYear.watchedTime)
                    tile("finished_videos", numbers.finishedCount.formatted())
                }
                // Children have no year, and it goes off together with the history
                if settings.remembersHistory && !settings.isKids { YearSection(entries: history.entries) }
                ranking("most_watched_series", numbers.topSeries)
                ranking("most_watched_channels", numbers.topChannels)
            }
            .padding(.horizontal, pageMargin)
            .environment(\.pageMargin, 0)
            .padding(.bottom, Layout.pageBottomSpacing)
        }
        .foregroundStyle(.white)
        .background(Color.zappBackground)
        .navigationTitle("statistics")
    }

    private func tile(_ title: LocalizedStringKey, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.barlow(.subheadline)).foregroundStyle(Color.zappSecondaryText)
            Text(value).font(.barlow(.headline)).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, minHeight: 84, alignment: .leading)
        .padding(.horizontal, 16)
        .background(Color.zappSurface, in: .rect(cornerRadius: Layout.panelCornerRadius))
        .accessibilityElement(children: .combine)
    }

    /// The bars compare with the first one.
    @ViewBuilder
    private func ranking(_ title: LocalizedStringKey, _ totals: [WatchTotal]) -> some View {
        if let most = totals.first?.seconds, most > 0 {
            Text(title)
                .font(.barlow(.title3))
                .accessibilityAddTraits(.isHeader)
                .padding(.top, Layout.rowTopSpacing)
            ForEach(totals, id: \.title) { total in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(total.title).font(.barlow(.headline)).frame(maxWidth: .infinity, alignment: .leading)
                        Text(total.seconds.watchedTime).font(.barlow(.subheadline)).foregroundStyle(Color.zappSecondaryText)
                    }
                    WatchProgressBar(progress: Double(total.seconds) / Double(most)).accessibilityHidden(true)
                }
                .padding(.top, 16)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

extension Int {
    /// Seconds as "3 Std. 20 Min.", "3 Std." or "20 Min."
    var watchedTime: String {
        let minutes = self % 3600 / 60
        if self < 3600 { return String(localized: "\(minutes) minutes") }
        if minutes == 0 { return String(localized: "hours \(self / 3600)") }
        return String(localized: "hours_minutes \(self / 3600) \(minutes)")
    }
}

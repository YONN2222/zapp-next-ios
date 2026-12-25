import Foundation

/// Decides when the user hears of what. Nothing here touches the system.
enum NotificationPlan {
    /// The system keeps at most 64 pending ones of an app.
    static let maximumCount = 60
    private static let nightBegin = 22
    private static let nightEnd = 8
    /// When people decide what to watch.
    private static let expiryHour = 18

    static func reminders(_ reminders: [ProgramReminder], filter: ChannelFilter, now: Date = Date()) -> [PlannedNotification] {
        reminders.filter { $0.notifiesAt > now && filter.shows(liveId: $0.channelId) }.map { reminder in
            let time = reminder.start.formatted(date: .omitted, time: .shortened)
            return PlannedNotification(
                kind: .reminder, id: reminder.id, title: reminder.title,
                body: String(localized: "reminder_starts \(time) \(reminder.channelName)"),
                date: reminder.notifiesAt, target: .channel(reminder.channelId)
            )
        }
    }

    /// One for all videos that end on the same day, in the evening before.
    static func expiring(
        saved: [CatalogItem], started: [PersistedMediathekShow], now: Date = Date(), calendar: Calendar = .current
    ) -> [PlannedNotification] {
        var known = Set(started.filter(\.isFinished).map(\.apiId))
        let items = (started.compactMap(\.show.catalogItem) + saved).filter { item in
            (item.availableUntil ?? .distantPast) > now && known.insert(item.libraryId).inserted
        }
        let itemsByDay = Dictionary(grouping: items) { calendar.startOfDay(for: $0.availableUntil ?? .distantPast) }
        return itemsByDay.compactMap { day, items in
            guard let dayBefore = calendar.date(byAdding: .day, value: -1, to: day),
                  let date = calendar.date(bySettingHour: expiryHour, minute: 0, second: 0, of: dayBefore), date > now else { return nil }
            return PlannedNotification(
                kind: .expiry, id: String(Int(day.timeIntervalSince1970)), title: String(localized: "row_expiring"),
                body: String(localized: "expires_tomorrow \(items.map { name(of: $0) }.joined(separator: ", "))"),
                date: date, target: items.count == 1 ? .details(items[0]) : .myList
            )
        }
        .sorted { $0.date < $1.date }
    }

    static func newEpisodes(of series: FollowedSeries, titles: [String], now: Date = Date(), calendar: Calendar = .current) -> PlannedNotification {
        let count = series.waiting?.count ?? titles.count
        let body = count == 1 && titles.count == 1
            ? String(localized: "new_episode \(titles[0])")
            : String(localized: "new_episodes \(count)")
        return PlannedNotification(
            kind: .episodes, id: series.id, title: series.item.title, body: body,
            date: afterNight(now, calendar: calendar), target: .details(series.item)
        )
    }

    /// Nobody is woken up: between 22 and 8 o'clock everything waits for the morning.
    static func afterNight(_ date: Date, calendar: Calendar = .current) -> Date {
        let hour = calendar.component(.hour, from: date)
        guard hour >= nightBegin || hour < nightEnd else { return date }
        let morning = calendar.date(bySettingHour: nightEnd, minute: 0, second: 0, of: date) ?? date
        return hour < nightEnd ? morning : calendar.date(byAdding: .day, value: 1, to: morning) ?? date
    }

    /// An episode alone would only be "Folge 3".
    private static func name(of item: CatalogItem) -> String {
        guard item.seriesId != nil, let series = item.subtitle, !series.isEmpty, series != item.title else { return item.title }
        return "\(series): \(item.title)"
    }
}

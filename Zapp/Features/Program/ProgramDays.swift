import Foundation

/// The days of the programme. They begin in the morning, so the night still belongs to the day before.
nonisolated enum ProgramDays {
    /// The broadcasters publish one week.
    private static let count = 7
    private static let beginHour = 5
    private static let beginMinute = 30

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin") ?? .current
        return calendar
    }()

    /// Noon of every day in Germany, the running one first.
    static func next(from now: Date = Date()) -> [Date] {
        let time = calendar.dateComponents([.hour, .minute], from: now)
        let isNight = (time.hour ?? 0, time.minute ?? 0) < (beginHour, beginMinute)
        let noon = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: now) ?? now
        return (0..<count).compactMap { calendar.date(byAdding: .day, value: isNight ? $0 - 1 : $0, to: noon) }
    }
}

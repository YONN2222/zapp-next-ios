import Combine
import Foundation

/// A show of the programme the user wants to be reminded of.
nonisolated struct ProgramReminder: Codable, Identifiable, Hashable, Sendable {
    /// Minutes between the notification and the start.
    static let minutesBefore = 5

    let channelId: String
    let channelName: String
    let title: String
    let start: Date

    var id: String { "\(channelId) \(Int(start.timeIntervalSince1970))" }
    var notifiesAt: Date { start.addingTimeInterval(TimeInterval(-Self.minutesBefore * 60)) }
}

/// The reminders of a profile.
@MainActor
final class ReminderStore: ObservableObject {
    @Published private(set) var reminders: [ProgramReminder] {
        didSet { storage.saveJSON(reminders, forKey: key) }
    }

    private let storage: any ListStorage
    private let key = "reminders"

    init(storage: any ListStorage, now: Date = Date()) {
        self.storage = storage
        let stored: [ProgramReminder] = storage.loadJSON(forKey: key) ?? []
        reminders = stored.filter { $0.start > now }
    }

    func contains(_ reminder: ProgramReminder) -> Bool {
        reminders.contains { $0.id == reminder.id }
    }

    func toggle(_ reminder: ProgramReminder) {
        if contains(reminder) {
            reminders.removeAll { $0.id == reminder.id }
        } else {
            reminders.append(reminder)
        }
    }
}

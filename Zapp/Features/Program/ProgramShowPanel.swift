import SwiftUI

/// One show with its text. Its channel can always be watched, later shows can be remembered.
struct ProgramShowPanel: View {
    @EnvironmentObject private var reminders: ReminderStore
    let show: Broadcast
    let channel: Channel
    let now: Date
    let onWatch: () -> Void
    @State private var isRefused = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(show.title).font(.barlow(.headline))
            Text(verbatim: show.start.formatted(.dateTime.weekday(.wide)) + ", "
                + (show.start..<show.end).formatted(date: .omitted, time: .shortened))
                .font(.barlow(.subheadline))
                .foregroundStyle(Color.zappSecondaryText)
            if show.isOn(at: now) {
                Button("watch_live", action: onWatch)
                    .mainButton()
                    .disabled(channel.streamUrl == nil)
                    .accessibilityIdentifier("program-watch")
            } else {
                if show.start > now { reminderButton }
                Button("watch_channel_live", action: onWatch)
                    .sideButton()
                    .disabled(channel.streamUrl == nil)
                    .accessibilityIdentifier("program-watch-channel")
            }
            if let description = show.description, !description.isEmpty { PanelText(description) }
        }
    }

    @ViewBuilder
    private var reminderButton: some View {
        let reminder = ProgramReminder(show, on: channel)
        let isSet = reminders.contains(reminder)
        Button {
            reminders.toggle(reminder)
            if !isSet { Task { await askForNotifications() } }
        } label: {
            Label(isSet ? "reminder_remove" : "reminder_add", systemImage: isSet ? "bell.slash" : "bell")
        }
        .sideButton()
        .sensoryFeedback(.selection, trigger: isSet)
        .accessibilityIdentifier("program-reminder")
        if isSet {
            if isRefused { NotificationsOffHint() } else { PanelText(String(localized: "reminder_hint")) }
        }
    }

    private func askForNotifications() async {
        _ = await LocalNotifications.shared.isAllowed(asking: true)
        isRefused = await LocalNotifications.shared.isRefused()
    }
}

extension ProgramReminder {
    init(_ show: Broadcast, on channel: Channel) {
        self.init(channelId: channel.id, channelName: channel.name, title: show.title, start: show.start)
    }
}

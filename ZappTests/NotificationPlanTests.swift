import Foundation
import Testing
import UserNotifications
@testable import Zapp

@MainActor
struct NotificationPlanTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return calendar
    }()

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour, minute: minute))!
    }

    private func film(_ id: String, until: Date?) -> CatalogItem {
        CatalogItem(id: id, source: .ard, kind: .video, title: id, availableUntil: until)
    }

    /// In the night of the 29th the clocks go forward.
    @Test(arguments: [
        (28, 21, 59, 28, 21, 59), (28, 22, 0, 29, 8, 0), (29, 3, 30, 29, 8, 0), (29, 7, 59, 29, 8, 0), (29, 8, 0, 29, 8, 0)
    ])
    func nobodyIsWokenUp(day: Int, hour: Int, minute: Int, wantedDay: Int, wantedHour: Int, wantedMinute: Int) {
        let planned = NotificationPlan.afterNight(date(day, hour, minute), calendar: calendar)
        #expect(planned == date(wantedDay, wantedHour, wantedMinute))
    }

    @Test func videosThatEndOnTheSameDayShareOneNotification() {
        let saved = [
            film("Eins", until: date(10, 23, 59)), film("Zwei", until: date(10, 6)),
            film("Drei", until: date(12, 23)), film("Vorbei", until: date(2, 20)), film("Bleibt", until: nil),
            // The evening before is over already
            film("Morgen", until: date(4, 23))
        ]
        let planned = NotificationPlan.expiring(saved: saved, started: [], now: date(3, 19), calendar: calendar)

        #expect(planned.map(\.date) == [date(9, 18), date(11, 18)])
        #expect(planned[0].body.hasSuffix("Eins, Zwei"))
        #expect(planned.map(\.target) == [.myList, .details(saved[2])])
    }

    @Test func watchedVideosDoNotRemindAnyMore() {
        let item = film("Film", until: date(10, 20))
        var show = MediathekShow(item: item)
        show.availableUntil = item.availableUntil
        var started = PersistedMediathekShow(show: show)
        started.playbackPosition = 50
        started.videoDuration = 100
        #expect(NotificationPlan.expiring(saved: [item], started: [started], now: date(3, 9), calendar: calendar).count == 1)
        started.playbackPosition = 100
        #expect(NotificationPlan.expiring(saved: [item], started: [started], now: date(3, 9), calendar: calendar).isEmpty)
    }

    @Test func remindersComeFiveMinutesBeforeAndNotForSwitchedOffChannels() throws {
        let arte = ProgramReminder(channelId: "arte", channelName: "ARTE", title: "Film", start: date(3, 20, 15))
        let late = ProgramReminder(channelId: "arte", channelName: "ARTE", title: "Gleich", start: date(3, 19, 4))
        let planned = NotificationPlan.reminders([arte, late], filter: ChannelFilter(), now: date(3, 19))
        #expect(planned.map(\.date) == [date(3, 20, 10)])
        #expect(planned.map(\.target) == [.channel("arte")])

        let entry = try #require(ChannelTable.shared.find(liveId: "arte"))
        let filter = ChannelFilter(mediathekenOff: [], channelsOff: [entry.channel])
        #expect(NotificationPlan.reminders([arte], filter: filter, now: date(3, 19)).isEmpty)
    }

    @Test func aTappedNotificationKnowsItsProfileAndPage() throws {
        let item = film("Film", until: nil)
        let planned = PlannedNotification(kind: .expiry, id: "1", title: "Titel", body: "Text", date: date(9, 18), target: .details(item))
        let profile = Profile(id: "lea", name: "Lea")
        let request = planned.request(for: profile, showsProfile: true, now: date(9, 17))

        let read = try #require(PlannedNotification.read(request.content.userInfo))
        #expect(read.profileId == "lea" && read.target == .details(item))
        #expect(request.content.subtitle == "Lea")
        #expect((request.trigger as? UNTimeIntervalNotificationTrigger)?.timeInterval == 3600)
        // Without this, a second profile would replace the notification of the first one
        #expect(request.identifier != planned.request(for: Profile(id: "tom", name: "Tom"), showsProfile: true).identifier)
    }

    @Test func onlyKnownAddressesOpenSomething() throws {
        #expect(AppTarget(url: try #require(URL(string: "zapp://channel?id=arte"))) == .channel("arte"))
        #expect(AppTarget(url: try #require(URL(string: "zapp://started?id=ard:Y3Jp%3D"))) == .started("ard:Y3Jp="))
        #expect(AppTarget(url: try #require(URL(string: "zapp://other?id=1"))) == nil)
        #expect(AppTarget(url: try #require(URL(string: "https://channel?id=arte"))) == nil)
    }
}

import Combine
import Foundation
import UIKit

/// Keeps the pending notifications right: for all profiles, whenever the app is opened or left or the list changes.
final class NotificationUpdater {
    static let shared = NotificationUpdater()

    private var subscriptions = Set<AnyCancellable>()

    /// Called once when the app starts.
    func start() {
        SeriesChecker.shared.register()

        NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)
            .sink { [weak self] _ in
                Task {
                    await self?.update()
                    await SeriesChecker.shared.checkAll()
                }
            }
            .store(in: &subscriptions)
        NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)
            .sink { [weak self] _ in
                SeriesChecker.shared.planNextCheck()
                Task { await self?.update() }
            }
            .store(in: &subscriptions)

        // A deleted profile takes its notifications with it
        ProfileStore.shared.$profiles
            .dropFirst()
            .debounce(for: .seconds(1), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in
                Task { await self?.update() }
            }
            .store(in: &subscriptions)

        ProfileStore.shared.$session
            .map { $0.reminders.$reminders.dropFirst() }
            .switchToLatest()
            .debounce(for: .seconds(1), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in
                Task { await self?.update() }
            }
            .store(in: &subscriptions)

        // Saving something that ends soon is a good moment to ask for the permission
        ProfileStore.shared.$session
            .map { session in
                session.savedItems.$titles.dropFirst().map { _ in }
                    .merge(with: session.collections.$collections.dropFirst().map { _ in })
            }
            .switchToLatest()
            .debounce(for: .seconds(1), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in
                Task { await self?.update(askingForExpiry: true) }
            }
            .store(in: &subscriptions)
    }

    func update(askingForExpiry: Bool = false) async {
        let store = ProfileStore.shared
        let planned = store.profiles.map { profile in
            let session = store.session(of: profile)
            let reminders = NotificationPlan.reminders(session.reminders.reminders, filter: session.settings.channelFilter)
            let saved = session.savedItems.items + session.collections.items
            let expiring = NotificationPlan.expiring(saved: saved, started: session.library.startedShows)
            return (profile: profile, notifications: reminders + expiring)
        }
        let soon = Date().addingTimeInterval(7 * 24 * 3600)
        let endsSoon = planned.contains { entry in
            entry.profile.id == store.active.id && entry.notifications.contains { $0.kind == .expiry && $0.date < soon }
        }
        guard await LocalNotifications.shared.isAllowed(asking: askingForExpiry && endsSoon) else { return }

        let nearest = planned
            .flatMap { entry in entry.notifications.map { (profile: entry.profile, notification: $0) } }
            .sorted { $0.notification.date < $1.notification.date }
            .prefix(NotificationPlan.maximumCount)
        let requests = nearest.map { $0.notification.request(for: $0.profile, showsProfile: store.profiles.count > 1) }
        await LocalNotifications.shared.replace([.reminder, .expiry], with: requests, profileIds: store.profiles.map(\.id))
    }
}

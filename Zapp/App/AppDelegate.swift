import UIKit
import UserNotifications

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        UIFont.useBarlowInBars()
        NotificationUpdater.shared.start()
        WidgetUpdater.shared.start()
        SyncStarter.shared.start()
        return true
    }

    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        PlayerPresenter.shared.orientations
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        LocalNotifications.shared.open(response.notification.request.content.userInfo)
        completionHandler()
    }

    /// A reminder also shows up while the app is open.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    /// The system started the app because it has finished downloads.
    func application(
        _ application: UIApplication, handleEventsForBackgroundURLSession identifier: String,
        completionHandler: @escaping () -> Void
    ) {
        if identifier == StreamDownloads.sessionIdentifier {
            StreamDownloads.shared.onBackgroundEventsDone = completionHandler
        } else {
            FileDownloads.shared.onBackgroundEventsDone[identifier] = completionHandler
        }
    }
}

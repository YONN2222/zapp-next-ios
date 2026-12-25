import SwiftUI
import Testing
import UIKit
@testable import Zapp

@MainActor
struct UsagePagesTests {
    @Test func aPageIsCountedOncePerOpening() async throws {
        let device = try #require(UserDefaults(suiteName: UUID().uuidString))
        let session = ProfileSession(
            profile: Profile(id: UUID().uuidString, name: "Test", picture: "red"), device: device, downloads: DownloadStore(defaults: device)
        )
        defer { ProfileStorage(profileId: session.profileId).delete() }
        let reporter = UsageReporter(target: UsageTarget(address: "https://numbers.test", websiteId: "website")) { true }
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true }
        let root = UIHostingController(rootView: Text(verbatim: "a").usageNumbers(mayAsk: false, reporter: reporter).session(session))
        window.rootViewController = root
        window.makeKeyAndVisible()
        try await wait { reporter.queue.count == 1 }

        // What the player does to the pages below it
        let player = UIViewController()
        player.modalPresentationStyle = .fullScreen
        await withCheckedContinuation { done in root.present(player, animated: false) { done.resume() } }
        try await Task.sleep(for: .milliseconds(300))
        await withCheckedContinuation { done in root.dismiss(animated: false) { done.resume() } }
        try await Task.sleep(for: .milliseconds(300))
        #expect(reporter.queue.count == 1)

        session.navigator.selection = .live
        try await wait { reporter.queue.count == 2 }
        session.navigator.selection = .home
        try await wait { reporter.queue.count == 3 }
        try await Task.sleep(for: .milliseconds(200))
        #expect(reporter.queue.count == 3)
    }
}

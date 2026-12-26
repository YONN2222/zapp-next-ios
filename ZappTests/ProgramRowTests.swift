import SwiftUI
import Testing
import UIKit
@testable import Zapp

@MainActor
struct ProgramRowTests {
    /// The sheet was empty when nothing else had drawn the row again since the tap.
    @Test func theSheetShowsTheTappedShow() async throws {
        try buildAccessibilityElements()
        let device = try #require(UserDefaults(suiteName: UUID().uuidString))
        let catalog = CatalogRepository(
            sources: [FakeCatalogSource(.ard)],
            homeRowsStore: HomeRowsStore(directory: .temporaryDirectory.appending(path: UUID().uuidString))
        )
        let now = Date()
        let show = Broadcast(title: "Tagesschau", start: now.addingTimeInterval(-60), end: now.addingTimeInterval(600), description: "Nachrichten")
        let row = ProgramRow(channel: Channel(id: "das_erste", name: "Das Erste"), shows: [show], now: now)
            .environmentObject(ReminderStore(storage: device))
            .environmentObject(PlaybackStarter(catalog: catalog))
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let root = UIHostingController(rootView: row)
        window.rootViewController = root
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        try await wait(seconds: 20) { element(in: root.view, where: { $0.contains("Tagesschau") }) != nil }
        let card = try #require(element(in: root.view) { $0.contains("Tagesschau") })
        #expect(card.accessibilityActivate())
        try await wait(seconds: 20) { root.presentedViewController?.viewIfLoaded?.window != nil }
        let sheet = try #require(root.presentedViewController)

        try await wait(seconds: 10) { element(in: sheet.view) { $0 == "Nachrichten" } != nil }
    }

    /// SwiftUI only builds them if somebody asks, like the tests of Xcode do.
    private func buildAccessibilityElements() throws {
        let library = dlopen("/usr/lib/libAccessibility.dylib", RTLD_NOW)
        let function = try #require(dlsym(library, "_AXSSetAutomationEnabled"))
        unsafeBitCast(function, to: (@convention(c) (Int32) -> Void).self)(1)
    }

    /// What VoiceOver finds, first match.
    private func element(in root: NSObject, where matches: (String) -> Bool) -> NSObject? {
        if let label = root.accessibilityLabel, matches(label) { return root }
        let views = (root as? UIView)?.subviews ?? []
        let elements = (root.accessibilityElements ?? []).compactMap { $0 as? NSObject }
        for child in elements + views {
            if let found = element(in: child, where: matches) { return found }
        }
        return nil
    }
}

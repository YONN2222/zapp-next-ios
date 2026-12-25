import Combine
import SwiftUI
import Testing
import UIKit
@testable import Zapp

@MainActor
struct TitledSheetTests {
    private final class Model: ObservableObject {
        @Published var isOpen = false
        var onDismiss: () -> Void = {}
    }

    private struct Page: View {
        @ObservedObject var model: Model

        var body: some View {
            Color.black.titledSheet("close", isPresented: $model.isOpen, onDismiss: { model.onDismiss() }) { Text(verbatim: "Sheet") }
        }
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<100 where !condition() { try await Task.sleep(for: .milliseconds(50)) }
        #expect(condition())
    }

    /// What "Watch live" on the sheet of the programme does: the player must not close together with the sheet.
    @Test func whatOpensAfterTheSheetStaysOpen() async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let model = Model()
        let window = UIWindow(windowScene: scene)
        let root = UIHostingController(rootView: Page(model: model))
        window.rootViewController = root
        window.isHidden = false
        defer { window.isHidden = true }
        let player = UIViewController()
        player.modalPresentationStyle = .fullScreen
        model.onDismiss = { root.present(player, animated: true) }

        model.isOpen = true
        try await waitUntil { root.presentedViewController != nil }
        model.isOpen = false
        try await waitUntil { root.presentedViewController === player }
        try await Task.sleep(for: .seconds(1))

        #expect(root.presentedViewController === player)
    }
}

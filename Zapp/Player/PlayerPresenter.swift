import SwiftUI
import UIKit

/// Shows the player above everything, also above open panels. SwiftUI can neither do that from every screen
/// nor turn the phone to landscape.
final class PlayerPresenter {
    static let shared = PlayerPresenter()

    private var controller: UIViewController?
    /// Called once when the player is gone.
    var onClosed: (() -> Void)?

    /// Phones show videos in landscape and everything else upright. Tablets turn as they like.
    var orientations: UIInterfaceOrientationMask {
        if UIDevice.current.userInterfaceIdiom == .pad { return .all }
        return controller == nil ? .portrait : .landscape
    }

    func show(_ playback: PlaybackStarter) {
        guard controller == nil, let top = topController else { return }
        // Something is just opening or closing
        if let transition = top.transitionCoordinator {
            transition.animate(alongsideTransition: nil) { _ in self.show(playback) }
            return
        }
        let view = FullScreenPlayerView()
            .environmentObject(playback)
            .appearance(AppSettings.shared)
        let controller = UIHostingController(rootView: view)
        controller.modalPresentationStyle = .fullScreen
        controller.modalTransitionStyle = .crossDissolve
        self.controller = controller
        top.present(controller, animated: true)
    }

    func dismiss() {
        guard let controller else { return }
        self.controller = nil
        // The presenter also closes an open panel, the player itself would close only that
        let presenter = controller.presentingViewController
        presenter?.setNeedsUpdateOfSupportedInterfaceOrientations()
        presenter?.dismiss(animated: true) {
            self.onClosed?()
            self.onClosed = nil
            SyncStarter.shared.onLeft()
        }
    }

    private var topController: UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        var top = (scene?.keyWindow ?? scene?.windows.first)?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}

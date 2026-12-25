import Combine

/// Which page is open.
@MainActor
final class Navigator: ObservableObject {
    @Published var selection = MainDestination.home
    @Published var paths: [MainDestination: [CatalogRoute]] = [:]
    @Published var showsSettings = false
    @Published var settingsPath: [SettingsPage] = []
    /// Waits here until the main view is there to open it.
    @Published var target: AppTarget?
    /// The start page is only opened once. The main view appears again whenever the player above it closes.
    var hasStarted = false
    /// A kids profile has none.
    private let hasSettings: Bool

    init(hasSettings: Bool = true) {
        self.hasSettings = hasSettings
    }

    /// Live streams have no page of their own, so they are left to the caller.
    func open(_ route: CatalogRoute) {
        paths[selection, default: []].append(route)
    }

    /// Opens the settings, or directly the page that changes the screen the user is on.
    func openSettings(_ page: SettingsPage? = nil) {
        guard hasSettings else { return }
        settingsPath = page.map { [$0] } ?? []
        showsSettings = true
    }

    /// The selected destination goes back to its first page.
    func select(_ destination: MainDestination) {
        if destination == selection {
            paths[destination] = []
        }
        selection = destination
    }
}

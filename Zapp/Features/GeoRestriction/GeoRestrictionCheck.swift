import Combine
import Foundation

/// Finds out whether the device is outside Germany and decides when to warn about blocked streams.
@MainActor
final class GeoRestrictionCheck: ObservableObject {
    @Published private(set) var showsWarning = false
    @Published private(set) var regionName = ""

    /// Each country is only looked at once until the app is opened again.
    private var checkedCountry: String?
    private var lookupTask: Task<Void, Never>?

    private let warningInterval: TimeInterval = 5 * 60
    private let lastWarningKey = "geoWarningLastShownAt"
    private let findCountry: () async -> String?
    private let defaults: UserDefaults

    init(
        defaults: UserDefaults = .standard,
        findCountry: @escaping () async -> String? = { await GeoRestrictionService.shared.currentCountryCode() }
    ) {
        self.defaults = defaults
        self.findCountry = findCountry
    }

    func restart() {
        checkedCountry = nil
        check()
    }

    /// Also when the network changes, the service decides whether it asks again.
    func check() {
        lookupTask?.cancel()
        lookupTask = Task {
            guard let country = await findCountry(), !Task.isCancelled, country != checkedCountry else { return }
            checkedCountry = country
            if country != "DE" { warn(country) }
        }
    }

    func acknowledgeWarning() {
        showsWarning = false
    }

    private func warn(_ country: String) {
        let now = Date().timeIntervalSince1970
        guard now - defaults.double(forKey: lastWarningKey) >= warningInterval else { return }

        regionName = Locale.current.localizedString(forRegionCode: country) ?? country
        defaults.set(now, forKey: lastWarningKey)
        showsWarning = true
    }
}

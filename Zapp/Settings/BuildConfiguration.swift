import Foundation

/// Decisions made when the app is built.
enum BuildConfiguration {
    // The build setting turns the environment variable ZAPP_DOWNLOADS into one of these conditions.
    #if ZAPP_DOWNLOADS_true
    nonisolated static let downloadsEnabled = true
    #elseif ZAPP_DOWNLOADS_false
    nonisolated static let downloadsEnabled = false
    #else
    #error("ZAPP_DOWNLOADS must be true, false or unset")
    #endif

    /// Where usage numbers go, nil without ZAPP_ANALYTICS_URL and ZAPP_ANALYTICS_ID.
    nonisolated static var usageTarget: UsageTarget? {
        UsageTarget(
            address: Bundle.main.object(forInfoDictionaryKey: "ZappAnalyticsURL") as? String,
            websiteId: Bundle.main.object(forInfoDictionaryKey: "ZappAnalyticsID") as? String
        )
    }
}

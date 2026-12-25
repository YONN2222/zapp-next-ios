/// Everything the usage numbers can count. Only fixed names, so nothing about a title or a person fits in.
nonisolated enum UsageEvent: Equatable {
    case appStart
    case page(UsagePage)
    case feature(UsageFeature)
}

/// The kind of a page, never what it shows.
nonisolated enum UsagePage: String, CaseIterable {
    case home, category, grid, details, live, search, myList = "my_list", settings, classic
}

nonisolated enum UsageFeature: String, CaseIterable {
    case downloadStarted = "download_started"
    case sleepTimer = "sleep_timer"
    case ownRowSaved = "own_row_saved"
}

/// The answer to the question whether usage numbers may be sent.
enum UsageConsent: String {
    case unasked, askedOnce, allowed, denied

    /// What counts while the question is open and if it is closed without an answer: it comes back once, then never again.
    /// Nil if there is nothing left to ask.
    var whileAsking: UsageConsent? {
        switch self {
        case .unasked: .askedOnce
        case .askedOnce: .denied
        case .allowed, .denied: nil
        }
    }
}

import Foundation

/// Sends usage numbers in batches. Does nothing without the build variables and without consent.
@MainActor
final class UsageReporter {
    static let shared = UsageReporter(target: BuildConfiguration.usageTarget) { AppSettings.shared.usageConsent == .allowed }

    private static let maximumCount = 50
    private static let batchSize = 10

    /// Only kept in memory.
    private(set) var queue: [UsageMessage] = []
    private var sending: Task<Void, Never>?
    private var countUntilSending = UsageReporter.batchSize
    private var hasAsked = false

    private let target: UsageTarget?
    private let client: HTTPClient
    private let isAllowed: () -> Bool

    init(target: UsageTarget?, client: HTTPClient = .live, isAllowed: @escaping () -> Bool) {
        self.target = target
        self.client = client
        self.isAllowed = isAllowed
    }

    /// Without the build variables there is neither a question nor a setting.
    var isAvailable: Bool { target != nil }

    /// True only once per start of the app, a change of the profile must not ask again.
    func mayAskNow() -> Bool {
        guard isAvailable, !hasAsked else { return false }
        hasAsked = true
        return true
    }

    func record(_ event: UsageEvent, at date: Date = Date()) {
        guard let target, isAllowed() else { return }
        queue.append(UsageMessage(event, at: date, websiteId: target.websiteId))
        if queue.count > Self.maximumCount { queue.removeFirst() }
        countUntilSending -= 1
        if countUntilSending <= 0 { send() }
    }

    /// If it fails, the events wait for the next batch. There is no other retry.
    @discardableResult
    func send() -> Task<Void, Never>? {
        guard let target, isAllowed(), sending == nil, !queue.isEmpty else { return nil }
        countUntilSending = Self.batchSize
        let batch = queue
        queue = []
        var request = URLRequest(url: target.batchAddress)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONEncoder().encode(batch)
        sending = Task {
            let isSent = (try? await client.load(request)) != nil
            guard !Task.isCancelled else { return }
            sending = nil
            if !isSent { queue = Array((batch + queue).suffix(Self.maximumCount)) }
        }
        return sending
    }

    /// Forgets everything that was not sent yet.
    func stop() {
        sending?.cancel()
        sending = nil
        queue = []
    }
}

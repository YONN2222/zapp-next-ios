import Foundation
import Testing
@testable import Zapp

@MainActor
final class UsageReporterTests {
    private let target = UsageTarget(address: "https://numbers.test", websiteId: "website")
    private let requests = Requests()
    private var isAllowed = true

    /// What the server was asked, and whether it can be reached.
    private actor Requests {
        private(set) var all: [URLRequest] = []
        private var isOffline = false

        func answer(_ request: URLRequest) throws -> Data {
            all.append(request)
            if isOffline { throw URLError(.notConnectedToInternet) }
            return Data()
        }

        func setOffline(_ isOffline: Bool) { self.isOffline = isOffline }
    }

    private func makeReporter(_ target: UsageTarget?) -> UsageReporter {
        let requests = requests
        let client = HTTPClient { try await requests.answer($0) }
        return UsageReporter(target: target, client: client) { [unowned self] in isAllowed }
    }

    private func messages(of request: URLRequest) throws -> [[String: Any]] {
        let body = try #require(request.httpBody)
        return try #require(try JSONSerialization.jsonObject(with: body) as? [[String: Any]])
    }

    @Test func nothingWithoutVariables() {
        for (address, id) in [(nil, nil), ("", ""), ("https://numbers.test", ""), ("", "website"), ("http://numbers.test", "website")] as [(String?, String?)] {
            let reporter = makeReporter(UsageTarget(address: address, websiteId: id))
            reporter.record(.appStart)
            #expect(reporter.queue.isEmpty)
            #expect(reporter.send() == nil)
            #expect(!reporter.isAvailable)
            #expect(!reporter.mayAskNow())
        }
    }

    @Test func nothingWithoutConsent() {
        isAllowed = false
        let reporter = makeReporter(target)
        for _ in 0..<20 { reporter.record(.page(.home)) }
        #expect(reporter.queue.isEmpty)
        #expect(reporter.send() == nil)
    }

    @Test func switchingOffEmptiesTheQueueAndTheRunningBatch() async {
        await requests.setOffline(true)
        let reporter = makeReporter(target)
        reporter.record(.page(.home))
        let sending = reporter.send()
        reporter.record(.page(.live))

        isAllowed = false
        reporter.stop()
        await sending?.value

        #expect(reporter.queue.isEmpty)
    }

    @Test func keepsTheNewestFiftyWhileOffline() async {
        await requests.setOffline(true)
        let reporter = makeReporter(target)
        for second in 0..<120 {
            reporter.record(.page(.home), at: Date(timeIntervalSince1970: Double(second)))
            if second % 10 == 9 { await reporter.send()?.value }
        }
        await reporter.send()?.value

        #expect(reporter.queue.map(\.payload.timestamp) == Array(70..<120))
    }

    @Test func sendsABatchOnceAndInTheFormatOfUmami() async throws {
        let reporter = makeReporter(target)
        reporter.record(.appStart)
        reporter.record(.page(.myList), at: Date(timeIntervalSince1970: 1_800_000_000))
        await reporter.send()?.value

        #expect(reporter.queue.isEmpty)
        #expect(reporter.send() == nil)
        let sent = await requests.all
        #expect(sent.count == 1)
        let request = try #require(sent.first)
        #expect(request.url?.absoluteString == "https://numbers.test/api/batch")
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")

        let all = try messages(of: request)
        #expect(all.map { $0["type"] as? String } == ["event", "event"])
        let start = try #require(all.first?["payload"] as? [String: Any])
        let page = try #require(all.last?["payload"] as? [String: Any])
        #expect(start["name"] as? String == "app_start")
        // Umami counts an event without a name as a page
        #expect(page["name"] == nil)
        #expect(page["url"] as? String == "/my_list")
        #expect(page["website"] as? String == "website")
        #expect(page["hostname"] as? String == "ios.zapp")
        // Umami drops the events of senders it takes for a program, without an error
        #expect((page["userAgent"] as? String)?.contains(") Zapp/") == true)
        #expect(page["timestamp"] as? Int == 1_800_000_000)
    }

    /// A new field has to be decided on purpose, and shown to the user in the list of what is sent.
    @Test func noEventHasAForbiddenField() async throws {
        let reporter = makeReporter(target)
        reporter.record(.appStart)
        for page in UsagePage.allCases.prefix(8) { reporter.record(.page(page)) }
        await reporter.send()?.value
        for feature in UsageFeature.allCases { reporter.record(.feature(feature)) }
        await reporter.send()?.value

        let allowed: Set = ["website", "hostname", "url", "name", "data", "language", "os", "device", "userAgent", "ip", "timestamp"]
        for message in try await requests.all.flatMap(messages) {
            let payload = try #require(message["payload"] as? [String: Any])
            #expect(allowed.isSuperset(of: payload.keys))
            #expect(payload["ip"] as? String == "127.0.0.1")
            let data = payload["data"] as? [String: Any] ?? [:]
            #expect(Set(["app_version", "system_version"]).isSuperset(of: data.keys))
        }
    }

    @Test func asksOnceMoreAndThenNeverAgain() {
        #expect(UsageConsent.unasked.whileAsking == .askedOnce)
        #expect(UsageConsent.askedOnce.whileAsking == .denied)
        #expect(UsageConsent.denied.whileAsking == nil)
        #expect(UsageConsent.allowed.whileAsking == nil)

        let reporter = makeReporter(target)
        #expect(reporter.mayAskNow())
        #expect(!reporter.mayAskNow())
    }
}

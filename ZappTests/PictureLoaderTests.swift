import Foundation
import Testing
import UIKit
@testable import Zapp

/// Delivers the same picture for every address after a moment, and counts the requests.
private actor PictureServer {
    private(set) var requests = 0
    private(set) var cancelled = 0
    private let delay: Duration
    private let picture: Data

    init(delay: Duration = .milliseconds(100), picture: Data) {
        self.delay = delay
        self.picture = picture
    }

    func answer() async throws -> Data {
        requests += 1
        do {
            try await Task.sleep(for: delay)
        } catch {
            cancelled += 1
            throw error
        }
        return picture
    }
}

private actor Order {
    private(set) var names: [String] = []
    private var answered: Set<String> = []
    private var answersAll = false

    func add(_ name: String) { names.append(name) }
    func answer(_ name: String) { answered.insert(name) }
    func answerAll() { answersAll = true }
    func isAnswered(_ name: String) -> Bool { answersAll || answered.contains(name) }
}

@MainActor
struct PictureLoaderTests {
    private let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    private let address = PictureSource.image(URL(string: "https://example.org/cover.jpg")!)

    private func picture(width: CGFloat, height: CGFloat) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).pngData { context in
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
    }

    private func loader(_ server: PictureServer) -> PictureLoader {
        PictureLoader(
            client: HTTPClient { _ in try await server.answer() },
            files: PictureFiles(directory: folder, maximumBytes: 1_000_000)
        )
    }

    private func wait(until condition: () async -> Bool) async throws {
        for _ in 0..<200 {
            if await condition() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        Issue.record("Waited in vain")
    }

    @Test func serverWithTooManyRequestsGetsABreak() async throws {
        let server = PictureServer(picture: picture(width: 960, height: 540))
        let busyUntil = Date().addingTimeInterval(0.15)
        let client = HTTPClient { _ in
            let data = try await server.answer()
            if Date() < busyUntil { throw HTTPClient.StatusError(statusCode: 429) }
            return data
        }
        let loader = PictureLoader(client: client, files: PictureFiles(directory: folder, maximumBytes: 1_000_000), pause: 0.2)

        _ = try await loader.picture(address, pixelWidth: 480)
        #expect(await server.requests == 2)
    }

    /// ZDF refuses for a while. Before, all waiting pictures used up their attempts at once and stayed away.
    @Test func aWholePageOfPicturesSurvivesALongBreak() async throws {
        let server = PictureServer(delay: .milliseconds(10), picture: picture(width: 96, height: 54))
        let busyUntil = Date().addingTimeInterval(1)
        let client = HTTPClient { _ in
            let data = try await server.answer()
            if Date() < busyUntil { throw HTTPClient.StatusError(statusCode: 429) }
            return data
        }
        let loader = PictureLoader(client: client, files: PictureFiles(directory: folder, maximumBytes: 1_000_000), pause: 0.05)

        let loaded = await withTaskGroup(of: Bool.self) { group in
            for number in 0..<20 {
                let address = PictureSource.image(URL(string: "https://example.org/\(number).jpg")!)
                group.addTask { (try? await loader.picture(address, pixelWidth: 100)) != nil }
            }
            return await group.reduce(0) { $0 + ($1 ? 1 : 0) }
        }

        #expect(loaded == 20)
        #expect(await server.requests < 60)
    }

    @Test func aStrictServerGetsAFewPicturesAndThenASteadyPace() async throws {
        let server = PictureServer(delay: .zero, picture: picture(width: 96, height: 54))
        let loader = PictureLoader(
            client: HTTPClient { _ in try await server.answer() },
            files: PictureFiles(directory: folder, maximumBytes: 1_000_000),
            paces: ["example.org": PictureQueue.Pace(burst: 5, perSecond: 10)]
        )
        let start = ContinuousClock.now
        let tasks = (1...10).map { number in
            Task { try await loader.picture(.image(URL(string: "https://example.org/\(number).jpg")!), pixelWidth: 100) }
        }
        try await Task.sleep(for: .milliseconds(60))
        #expect(await server.requests == 5)
        for task in tasks { _ = try await task.value }

        // Five more at ten per second
        #expect(ContinuousClock.now - start >= .milliseconds(480))
        #expect(ContinuousClock.now - start < .seconds(2))
        #expect(await server.requests == 10)
    }

    @Test func theServerSaysHowLongThePauseIs() async throws {
        let server = PictureServer(delay: .zero, picture: picture(width: 96, height: 54))
        let client = HTTPClient { _ in
            let data = try await server.answer()
            if await server.requests == 1 { throw HTTPClient.StatusError(statusCode: 429, retryAfter: 0.4) }
            return data
        }
        let loader = PictureLoader(client: client, files: PictureFiles(directory: folder, maximumBytes: 1_000_000), pause: 0.01)

        let start = ContinuousClock.now
        _ = try await loader.picture(address, pixelWidth: 100)
        #expect(ContinuousClock.now - start >= .seconds(0.4))
        #expect(await server.requests == 2)

        let now = Date(timeIntervalSince1970: 1_798_092_000)
        #expect(HTTPClient.seconds(fromRetryAfter: "120") == 120)
        #expect(HTTPClient.seconds(fromRetryAfter: "Thu, 24 Dec 2026 06:01:00 GMT", now: now) == 60)
        #expect(HTTPClient.seconds(fromRetryAfter: "soon") == nil)
    }

    @Test func whatIsOnTheScreenGoesBeforeWhatIsAhead() async throws {
        let gate = picture(width: 96, height: 54)
        let order = Order()
        let client = HTTPClient { request in
            let name = request.url?.lastPathComponent ?? ""
            await order.add(name)
            while await !order.isAnswered(name) { try await Task.sleep(for: .milliseconds(5)) }
            return gate
        }
        let loader = PictureLoader(client: client, files: PictureFiles(directory: folder, maximumBytes: 1_000_000))
        func load(_ name: String, isAhead: Bool) -> Task<Void, any Error> {
            let address = PictureSource.image(URL(string: "https://example.org/\(name)")!)
            return Task { _ = try await loader.picture(address, pixelWidth: 100, isAhead: isAhead) }
        }

        func waiting() async -> [String: Bool] {
            let waiting = await loader.queue.servers["example.org"]?.waiting ?? []
            return Dictionary(uniqueKeysWithValues: waiting.map { ($0.url.lastPathComponent, $0.isAhead) })
        }

        // Four run, the rest has to wait
        var tasks = (1...4).map { load("ahead\($0)", isAhead: true) }
        try await wait { await order.names.count == 4 }
        tasks += [load("ahead5", isAhead: true), load("ahead6", isAhead: true)]
        try await wait { await waiting() == ["ahead5": true, "ahead6": true] }
        tasks.append(load("visible", isAhead: false))
        // Now it is on the screen as well
        tasks.append(load("ahead6", isAhead: false))
        try await wait { await waiting() == ["ahead5": true, "ahead6": false, "visible": false] }
        // One place after the other gets free, otherwise the last three start at the same moment
        await order.answer("ahead1")
        try await wait { await order.names.count == 5 }
        await order.answer("ahead2")
        try await wait { await order.names.count == 6 }
        await order.answerAll()
        for task in tasks { try await task.value }

        let names = await order.names
        #expect(names.count == 7)
        #expect(Set(names[4...5]) == ["visible", "ahead6"])
        #expect(names.last == "ahead5")
    }

    @Test func theSamePictureIsLoadedOnce() async throws {
        let server = PictureServer(picture: picture(width: 960, height: 540))
        let loader = loader(server)

        async let card = loader.picture(address, pixelWidth: 400)
        async let sameCard = loader.picture(address, pixelWidth: 400)
        async let hero = loader.picture(address, pixelWidth: 900)
        let widths = try await [card, sameCard, hero].map(\.size.width)

        #expect(widths == [400, 400, 900])
        #expect(loader.inMemory(address, pixelWidth: 400) != nil)

        loader.removeFromMemory()
        #expect(loader.inMemory(address, pixelWidth: 400) == nil)
        _ = try await loader.picture(address, pixelWidth: 400)
        #expect(await server.requests == 1)
    }

    @Test(arguments: [(960.0, 480.0), (300.0, 450.0)])
    func smallPicturesKeepTheirSizeAndLargeOnesTheirShape(width: Double, height: Double) async throws {
        let loader = loader(PictureServer(picture: picture(width: width, height: height)))

        let size = try await loader.picture(address, pixelWidth: 600).size

        #expect(size == CGSize(width: min(width, 600), height: min(width, 600) * height / width))
    }

    @Test func requestThatIsOnItsWayIsFinishedAndKept() async throws {
        let server = PictureServer(delay: .milliseconds(500), picture: picture(width: 10, height: 10))
        let loader = loader(server)
        let first = Task { try await loader.picture(address, pixelWidth: 100) }
        let second = Task { try await loader.picture(address, pixelWidth: 100) }
        try await wait { await server.requests == 1 }
        // Both have to wait before one gives up
        try await Task.sleep(for: .milliseconds(50))

        first.cancel()
        _ = try await second.value
        #expect(await server.cancelled == 0)

        let other = PictureSource.image(URL(string: "https://example.org/other.jpg")!)
        let only = Task { try await loader.picture(other, pixelWidth: 100) }
        try await wait { await server.requests == 2 }
        only.cancel()
        try await Task.sleep(for: .milliseconds(50))
        // The card comes back
        _ = try await loader.picture(other, pixelWidth: 100)
        #expect(await server.cancelled == 0)
        #expect(await server.requests == 2)
    }

    /// A card that is scrolled away and comes right back, at many different moments.
    @Test(arguments: [true, false])
    func whoeverComesRightBackCausesNoSecondRequest(isOnItsWay: Bool) async throws {
        let server = PictureServer(delay: .milliseconds(20), picture: picture(width: 96, height: 54))
        let loader = loader(server)
        for round in 0..<200 {
            let source = PictureSource.image(try #require(URL(string: "https://example.org/\(round).jpg")))
            let left = Task { try await loader.picture(source, pixelWidth: 100) }
            if isOnItsWay {
                try await wait { await server.requests > round }
            } else {
                for _ in 0..<round % 40 { await Task.yield() }
            }
            left.cancel()
            for _ in 0..<round % 8 { await Task.yield() }
            _ = try await loader.picture(source, pixelWidth: 100)
        }

        #expect(await server.requests == 200)
    }

    @Test func pictureNobodyWantsAnyMoreIsNotAskedFor() async throws {
        let server = PictureServer(delay: .milliseconds(200), picture: picture(width: 10, height: 10))
        let loader = loader(server)
        let tasks = (1...5).map { number in
            Task { try await loader.picture(.image(URL(string: "https://example.org/\(number).jpg")!), pixelWidth: 100) }
        }
        try await wait { await server.requests == 4 }
        // Whichever of them waits, only that one is dropped
        try await Task.sleep(for: .milliseconds(50))
        tasks.forEach { $0.cancel() }
        try await Task.sleep(for: .milliseconds(500))

        #expect(await server.requests == 4)
        #expect(await server.cancelled == 0)
    }

    @Test func aRefusedPictureThatNobodyWantsIsNotAskedForAgain() async throws {
        let server = PictureServer(picture: Data())
        let client = HTTPClient { _ in
            _ = try await server.answer()
            throw HTTPClient.StatusError(statusCode: 429)
        }
        let loader = PictureLoader(client: client, files: PictureFiles(directory: folder, maximumBytes: 1_000_000), pause: 0.02)
        let task = Task { try await loader.picture(address, pixelWidth: 100) }
        try await wait { await server.requests == 1 }

        task.cancel()
        try await Task.sleep(for: .milliseconds(600))

        #expect(await server.requests == 1)
    }

    @Test func failedPictureIsAskedForAgain() async throws {
        let server = PictureServer(picture: Data("no picture".utf8))
        let loader = loader(server)

        await #expect(throws: CocoaError.self) { try await loader.picture(address, pixelWidth: 100) }
        await #expect(throws: CocoaError.self) { try await loader.picture(address, pixelWidth: 100) }

        #expect(await server.requests == 2)
    }

    @Test func leastUsedFilesGoWhenThereIsNoRoom() async throws {
        let files = PictureFiles(directory: folder, maximumBytes: 1000)
        let part = Data(count: 300)
        for name in ["a", "b", "c"] {
            try await files.save(part, for: name)
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(await files.data(for: "a") != nil)

        try await files.save(part, for: "d")

        #expect(await files.data(for: "b") == nil)
        for name in ["a", "c", "d"] { #expect(await files.data(for: name) != nil, "\(name)") }
        #expect(await files.totalBytes() == 900)
        // The size is also known after a restart
        #expect(await PictureFiles(directory: folder, maximumBytes: 1000).totalBytes() == 900)
    }
}

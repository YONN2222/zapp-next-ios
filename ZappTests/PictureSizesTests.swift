import Foundation
import SwiftUI
import Testing
import UIKit
@testable import Zapp

/// A connection with 5 Mbit/s and an answer after 150 ms, everything shares it. The bytes are those measured at the broadcasters.
private actor SlowServer {
    private(set) var finished: [URL: ContinuousClock.Instant] = [:]
    private var isFreeAt = ContinuousClock.now
    private let picture: Data

    init(picture: Data) {
        self.picture = picture
    }

    func answer(_ url: URL) async throws -> Data {
        let size = Self.size(of: url)
        let start = max(isFreeAt, ContinuousClock.now + .milliseconds(150))
        isFreeAt = start + .seconds(Double(size) * 8 / 5_000_000)
        try await Task.sleep(until: isFreeAt)
        finished[url] = .now
        return picture
    }

    static func size(of url: URL) -> Int {
        let address = url.absoluteString
        let kilobytes = [
            "w=240": 11, "w=360": 22, "w=480": 58, "w=640": 89, "w=720": 80, "w=960": 197, "300x450": 19,
            "384x216": 20, "768x432": 71, "1280x720": 194
        ]
        return 1000 * (kilobytes.first { address.contains($0.key) }?.value ?? 20)
    }
}

@MainActor
struct PictureSizesTests {
    private let ard = URL(string: "https://api.ardmediathek.de/image-service/images/urn:ard:image:1?ch=a&w=960")!
    private let zdf = URL(string: "https://www.zdf.de/assets/hero-100~1280x720?cb=1")!
    private let arte = URL(string: "https://api-cdn.arte.tv/img/v2/image/a/768x432?type=TEXT")!

    @Test func theSmallestSharpSizeIsChosen() {
        func address(_ url: URL, _ width: Double) -> String { PictureSizes.address(url, pixelWidth: width).absoluteString }

        #expect(address(ard, 354).hasSuffix("?ch=a&w=360"))
        #expect(address(ard, 510).hasSuffix("&w=480"))
        #expect(address(ard, 3000).hasSuffix("&w=960"))
        #expect(address(zdf, 630).contains("~768x432?cb=1"))
        #expect(address(zdf, 1200).contains("~1280x720?cb=1"))
        #expect(address(URL(string: "https://www.zdf.de/assets/hero-100~1920x1080?cb=1")!, 2800).contains("~1920x1080?cb=1"))
        #expect(address(zdf, 2800).contains("~1280x720?cb=1"))
        #expect(address(arte, 630).contains("/620x350?type=TEXT"))
        #expect(address(URL(string: "https://il.srgssr.ch/images/?imageUrl=a&width=480&format=jpg")!, 1206).contains("&width=960&"))
        // Nothing is known about these
        for text in ["https://www.phoenix.de/a.jpg", "https://api-cdn.arte.tv/img/v2/image/a/300x450?type=TEXT", "https://www.zdf.de/a.jpg"] {
            #expect(address(URL(string: text)!, 100) == text)
        }
    }

    @Test func savingDataTakesOneStepLess() {
        #expect(PictureSizes.address(zdf, pixelWidth: 630, isOneStepSmaller: true).absoluteString.contains("~384x216"))
        #expect(PictureSizes.address(zdf, pixelWidth: 100, isOneStepSmaller: true).absoluteString.contains("~384x216"))
    }

    @Test func aStoredSmallPictureIsThereAtOnce() async throws {
        let picture = UIGraphicsImageRenderer(size: CGSize(width: 16, height: 9)).pngData { $0.fill(CGRect(x: 0, y: 0, width: 16, height: 9)) }
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        let loader = PictureLoader(client: HTTPClient { _ in picture }, files: PictureFiles(directory: folder, maximumBytes: 1_000_000))
        let large = PictureSource.image(ard)
        #expect(await loader.stored(large, pixelWidth: 1000) == nil)

        _ = try await loader.picture(large.sized(for: 170, scale: 3, isOneStepSmaller: false), pixelWidth: 600)
        #expect(await loader.stored(large, pixelWidth: 1000)?.isComplete == false)
        _ = try await loader.picture(large, pixelWidth: 1000)
        #expect(await loader.stored(large, pixelWidth: 1000)?.isComplete == true)
    }

    /// The same page twice: as it was with one size for everything, and with the sizes of the cards.
    @Test func theCoversOfHomeAreThereSoon() async throws {
        let before = try await openHome(address: { source, number, isPoster in
            let size = source == .zdf ? "~1280x720" : isPoster ? "w=720" : "w=960"
            return "https://\(source.rawValue).test/\(number)?\(size)"
        })
        let after = try await openHome(address: { source, number, isPoster in
            source == .zdf ? "https://www.zdf.de/assets/\(number)~1280x720?cb=1"
                : "https://api.ardmediathek.de/image-service/images/\(number)?w=\(isPoster ? 720 : 960)"
        })

        print("TIME covers of home, before: \(before.seconds) s, \(before.bytes) bytes, after: \(after.seconds) s, \(after.bytes) bytes")
        #expect(after.seconds < before.seconds)
        #expect(after.bytes * 5 < before.bytes * 2)
    }

    /// How long until everything has loaded that can be seen at the start, and how many bytes that is.
    private func openHome(address: (Broadcaster, Int, Bool) -> String) async throws -> (seconds: Double, bytes: Int) {
        let picture = UIGraphicsImageRenderer(size: CGSize(width: 16, height: 9)).pngData { $0.fill(CGRect(x: 0, y: 0, width: 16, height: 9)) }
        let server = SlowServer(picture: picture)
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        let loader = PictureLoader(
            client: HTTPClient { request in try await server.answer(try #require(request.url)) },
            files: PictureFiles(directory: folder, maximumBytes: 10_000_000)
        )
        let rows = (0..<6).map { row in
            let source = row % 2 == 0 ? Broadcaster.ard : .zdf
            return CatalogRow(id: "row\(row)", title: "Reihe \(row)", items: (0..<12).map { index in
                let number = row * 100 + index
                var item = CatalogItem(id: "\(number)", source: source, kind: .series, title: "Serie \(number)")
                item.landscapeImageUrl = URL(string: address(source, number, false))
                if source == .ard { item.portraitImageUrl = URL(string: address(source, number, true)) }
                return item
            })
        }
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let start = ContinuousClock.now
        window.rootViewController = UIHostingController(rootView: ScrollView {
            LazyVStack(alignment: .leading) { CatalogRows(rows: rows, onOpen: { _ in }, onShowAll: { _ in }) }
        }
        .environment(\.pictureLoader, loader))
        window.isHidden = false
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }
        // Three posters or two landscape pictures of each of the first four rows
        let visible = (0..<4).flatMap { row in (0..<(row % 2 == 0 ? 3 : 2)).map { "/\(row * 100 + $0)" } }
        for _ in 0..<400 {
            let finished = await server.finished
            let times = visible.map { name in finished.first { $0.key.path().hasSuffix(name) || $0.key.path().contains(name + "~") }?.value }
            if !times.contains(nil), let last = times.compactMap({ $0 }).max() {
                // What loads ahead depends on chance, so only the visible ones count
                let addresses = visible.compactMap { name in finished.keys.first { $0.path().hasSuffix(name) || $0.path().contains(name + "~") } }
                return ((last - start) / .seconds(1), addresses.map(SlowServer.size).reduce(0, +))
            }
            try await Task.sleep(for: .milliseconds(50))
        }
        Issue.record("Covers are missing")
        return (0, 0)
    }
}

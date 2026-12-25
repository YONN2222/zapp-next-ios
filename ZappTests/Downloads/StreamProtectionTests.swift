import Foundation
import Testing
@testable import Zapp

struct StreamProtectionTests {
    private let main = """
    #EXTM3U
    #EXT-X-STREAM-INF:AVERAGE-BANDWIDTH=900000,BANDWIDTH=1000000,RESOLUTION=640x360
    small/index.m3u8
    #EXT-X-STREAM-INF:BANDWIDTH=3000000,RESOLUTION=1280x720

    https://b.test/large.m3u8
    """
    private let parts = "#EXTM3U\n#EXTINF:4,\n1.ts\n"

    private func isProtected(_ bitRate: Double?, _ answers: [String: String]) async throws -> Bool {
        let client = HTTPClient { request in
            guard let text = answers[request.url?.absoluteString ?? ""] else { throw URLError(.fileDoesNotExist) }
            return Data(text.utf8)
        }
        return try await StreamProtection.isProtected(#require(URL(string: "https://a.test/v/main.m3u8")), bitRate: bitRate, client: client)
    }

    @Test(arguments: [
        #"#EXT-X-KEY:METHOD=SAMPLE-AES,URI="skd://key",KEYFORMAT="com.apple.streamingkeydelivery""#,
        #"#EXT-X-KEY:METHOD=SAMPLE-AES-CTR,KEYFORMAT="urn:uuid:edef8ba9-79d6-4ace-a3c8-27dcd51d21ed",URI="data:text/plain;base64,AAAA""#
    ])
    func protectionThatOnlyTheChosenPictureNamesIsFound(key: String) async throws {
        let answers = ["https://a.test/v/main.m3u8": main, "https://a.test/v/small/index.m3u8": parts, "https://b.test/large.m3u8": "\(key)\n\(parts)"]
        #expect(try await isProtected(3_000_000, answers))
        #expect(try await !isProtected(1_000_000, answers))
        #expect(try await isProtected(nil, ["https://a.test/v/main.m3u8": "\(key.replacing("#EXT-X-KEY", with: "#EXT-X-SESSION-KEY"))\n\(main)"]))
    }

    @Test(arguments: ["", "#EXT-X-KEY:METHOD=NONE\n", #"#EXT-X-KEY:METHOD=AES-128,URI="key.bin""# + "\n", #"#EXT-X-KEY:METHOD=AES-128,URI="key.bin",KEYFORMAT="identity""# + "\n"])
    func freeStreamsStayFree(key: String) async throws {
        #expect(try await !isProtected(nil, ["https://a.test/v/main.m3u8": key + parts]))
    }

    /// Nobody knows whether it is protected, so it is not stored.
    @Test func aMissingPlaylistIsAFault() async {
        await #expect(throws: URLError.self) { try await isProtected(3_000_000, ["https://a.test/v/main.m3u8": main]) }
    }
}

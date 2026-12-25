import Foundation
import Testing
@testable import Zapp

/// Answers every request from `answers` by the end of its address, everything else is not found.
private func source(_ answers: [String: Data]) -> DwSource {
    DwSource(client: HTTPClient { request in
        let url = request.url?.absoluteString ?? ""
        guard let answer = answers.first(where: { url.hasSuffix($0.key) }) else {
            throw URLError(.fileDoesNotExist)
        }
        return answer.value
    })
}

/// Three pages of the list, the second and third are empty.
private func listSource() throws -> DwSource {
    let empty = Data(#"{"items":[]}"#.utf8)
    return source(["pageIndex=1": try Fixture.data("dw-list"), "pageIndex=2": empty, "pageIndex=3": empty])
}

struct DwSourceTests {
    private let item = CatalogItem(id: "80269062", source: .dw, kind: .video, title: "Video")

    @Test func homeShowsOnlyTheVideos() async throws {
        let rows = try await listSource().loadPage(.home)

        #expect(rows.map(\.id) == ["latest"])
        #expect(rows.first?.items.map(\.id) == ["80269062", "80270772"])
        #expect(rows.first?.items.first?.durationSeconds == 1564)
        let widest = rows.first?.items.last?.landscapeImageUrl?.absoluteString
        #expect(widest == "https://static.dw.com/image/80258691_302.jpg")
    }

    @Test func documentariesAreTheLongVideos() async throws {
        let rows = try await listSource().loadPage(.documentaries)

        #expect(rows.first?.items.map(\.id) == ["80269062"])
    }

    @Test(arguments: [CatalogPage.series, .films])
    func otherPagesAreEmpty(page: CatalogPage) async throws {
        #expect(try await source([:]).loadPage(page).isEmpty)
    }

    @Test func videoHasAllQualities() async throws {
        let dw = source(["/detail/video/80269062": try Fixture.data("dw-video")])

        let show = try await dw.loadVideo(item)

        #expect(show.topic == "Global Us")
        #expect(show.duration == 1564)
        #expect(show.timestamp == 1_797_885_432)
        #expect(show.url_hls == "https://hlsvod.dw.com/i/gld/master.m3u8")
        #expect(show.url_video.hasSuffix("gld_960x540.mp4"))
        #expect(show.url_video_low?.hasSuffix("gld_480x270.mp4") == true)
        #expect(show.url_video_hd?.hasSuffix("gld_1920x1080.mp4") == true)
        #expect(show.url_website == "https://p.dw.com/p/5QneI")
    }

    @Test func videoWithoutHttpsThrows() async {
        let answer = #"{"mainContent":{"sources":[{"format":"mp4","url":"http://dw.test/a.mp4"}]}}"#
        let dw = source(["/detail/video/80269062": Data(answer.utf8)])

        await #expect(throws: DwError.noStream) {
            try await dw.loadVideo(item)
        }
    }

    @Test func searchMatchesTitleAndTeaser() async throws {
        let dw = try listSource()

        #expect(try await dw.search("schutzräume").map(\.id) == ["80270772"])
        #expect(try await dw.search("Pakistan.").map(\.id) == ["80269062"])
        #expect(try await dw.search("Fussball").isEmpty)
    }
}

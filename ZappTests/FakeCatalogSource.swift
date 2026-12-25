import Foundation
@testable import Zapp

/// Answers with whatever the test puts in, and counts how often it was asked.
@MainActor
final class FakeCatalogSource: CatalogSource {
    nonisolated let broadcaster: Broadcaster
    var rows: [CatalogRow] = []
    var results: [CatalogItem] = []
    var recommendations: [CatalogItem] = []
    var seasons: [Season] = []
    /// Answers of `loadEpisodes` by the name of the page.
    var episodePages: [String: EpisodePage] = [:]
    var rowPages: [String: CatalogItemPage] = [:]
    private(set) var requestedPages: [String] = []
    var error: (any Error)?
    var videoError: (any Error)?
    /// The rating that only the page of the video names.
    var videoAge: Int?
    /// Its videos have nothing that can be stored.
    var hasNoFile = false
    var delay = Duration.zero
    /// Its search does not answer before this is false again.
    var isHeld = false
    /// Asked before every page, for tests with a server that refuses.
    var client: HTTPClient?
    private(set) var pageRequests = 0
    private(set) var pages: [CatalogPage] = []
    private(set) var homeGroups: [Set<String>] = []
    private(set) var seriesRequests = 0
    private(set) var recommendationRequests = 0
    private(set) var videoRequests = 0
    private(set) var queries: [String] = []

    init(_ broadcaster: Broadcaster, rows: [CatalogRow] = [], error: (any Error)? = nil) {
        self.broadcaster = broadcaster
        self.rows = rows
        self.error = error
    }

    @MainActor func loadPage(_ page: CatalogPage) async throws -> [CatalogRow] {
        pageRequests += 1
        pages.append(page)
        try await Task.sleep(for: delay)
        if let client { _ = try await client.get(URL(string: "https://zdf.test/page")!) }
        if let error { throw error }
        return rows
    }

    @MainActor func loadHome(_ groups: Set<String>) async throws -> [CatalogRow] {
        homeGroups.append(groups)
        return try await loadPage(.home)
    }

    @MainActor func loadRowPage(_ page: String) async throws -> CatalogItemPage {
        requestedPages.append(page)
        try await Task.sleep(for: delay)
        guard let answer = rowPages[page] else { throw URLError(.fileDoesNotExist) }
        return answer
    }

    @MainActor func loadSeries(_ item: CatalogItem) async throws -> SeriesDetails {
        seriesRequests += 1
        if let error { throw error }
        return SeriesDetails(item: item, seasons: seasons)
    }

    @MainActor func loadEpisodes(of item: CatalogItem, page: String) async throws -> EpisodePage {
        requestedPages.append(page)
        try await Task.sleep(for: delay)
        if let error { throw error }
        guard let answer = episodePages[page] else { throw URLError(.fileDoesNotExist) }
        return answer
    }

    @MainActor func loadVideo(_ item: CatalogItem) async throws -> MediathekShow {
        videoRequests += 1
        if let error = error ?? videoError { throw error }
        try await Task.sleep(for: delay)
        var show = MediathekShow(
            id: item.id, topic: "", title: item.title, description: nil, channel: "ARD", timestamp: 0, size: 0,
            duration: nil, filmlisteTimestamp: 0, url_website: nil, url_video: "https://example.org/video.mp4",
            url_video_low: nil, url_video_hd: nil
        )
        show.minimumAge = videoAge
        if hasNoFile { show.url_video = "" }
        return show
    }

    @MainActor func loadRecommendations(for item: CatalogItem) async throws -> [CatalogItem] {
        recommendationRequests += 1
        try await Task.sleep(for: delay)
        if let error { throw error }
        return recommendations
    }

    @MainActor func search(_ query: String) async throws -> [CatalogItem] {
        queries.append(query)
        while isHeld { try await Task.sleep(for: .milliseconds(5)) }
        try await Task.sleep(for: delay)
        if let error { throw error }
        return results
    }
}

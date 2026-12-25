import Foundation
import OSLog

/// What the public website hands to every anonymous visitor. Kept in memory only, never logged.
nonisolated struct ZdfSession: Sendable {
    let apiToken: String
    let videoToken: String
    let expiresAt: Date
    let appId: String
    let webAppId: String
    let playerId: String
    let homeCanonical: String
}

nonisolated extension ZdfSession {
    /// Only characters that are allowed in a header, so a broken value never reaches a request.
    private static let value = "[A-Za-z0-9._~+/=-]+"

    init(homePage html: String) throws {
        // The values are part of a script, where all quotes are escaped
        let text = html.replacingOccurrences(of: "\\\"", with: "\"")

        func find(_ name: String, _ pattern: String) throws -> [String] {
            guard let match = try Regex(pattern).firstMatch(in: text) else {
                throw ZdfError("ZDF home page has no \(name).")
            }
            return match.output.dropFirst().map { String($0.substring ?? "") }
        }

        func findToken(_ name: String) throws -> (token: String, expiresAt: Date) {
            let groups = try find(name, "\"\(name)\":\\{\"apiToken\":\"(\(Self.value))\",\"expiresAt\":\"([^\"]+)\"")
            guard let expiresAt = Date(iso: groups[1]) else {
                throw ZdfError("ZDF home page has an unreadable expiry date for \(name).")
            }
            return (groups[0], expiresAt)
        }

        let api = try findToken("appToken")
        let video = try findToken("videoToken")

        apiToken = api.token
        videoToken = video.token
        expiresAt = min(api.expiresAt, video.expiresAt)
        appId = try find("appId", "\"contentAggregator\":\\{\"appId\":\"(\(Self.value))\"")[0]
        webAppId = try find("web appId", "\"appId\":\"(zdf-web-[A-Za-z0-9-]+)\"")[0]
        playerId = try find("playerId", "\"ptmdPlayerId\":\"(\(Self.value))\"")[0]
        // The name looks editorial, so it is read from the page and only guessed if that fails
        let canonical = try? find("home canonical", "\"collection\":\\{\"canonical\":\"(\(Self.value))\"")[0]
        if canonical == nil {
            zdfLog.warning("ZDF home page names no start collection, using the known one")
        }
        homeCanonical = canonical ?? "mt2025-startseite-100"
    }
}

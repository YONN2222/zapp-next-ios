import Foundation

/// A title on the list of the user. Also part of the backup file, so Android uses the same names.
nonisolated struct SavedTitle: Identifiable, Equatable, Sendable {
    nonisolated enum Content: Equatable, Sendable {
        /// Has a page in the catalog, can also be a whole series.
        case item(CatalogItem)
        /// Only known to the classic search.
        case show(MediathekShow)
    }

    let content: Content
    let savedAt: Date

    var id: String {
        switch content {
        case .item(let item): item.libraryId
        case .show(let show): show.id
        }
    }

    var name: String {
        switch content {
        case .item(let item): item.title
        case .show(let show): show.title
        }
    }

    /// Nil for a video of the classic search.
    var item: CatalogItem? {
        if case .item(let item) = content { item } else { nil }
    }
}

/// Stored as { "item": ..., "savedAt": ... } or { "show": ..., "savedAt": ... }.
nonisolated extension SavedTitle: Codable {
    private enum CodingKeys: CodingKey {
        case item, show, savedAt
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        savedAt = try container.decode(Date.self, forKey: .savedAt)
        if let item = try container.decodeIfPresent(CatalogItem.self, forKey: .item) {
            content = .item(item)
        } else {
            content = .show(try container.decode(MediathekShow.self, forKey: .show))
        }
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(savedAt, forKey: .savedAt)
        switch content {
        case .item(let item): try container.encode(item, forKey: .item)
        case .show(let show): try container.encode(show, forKey: .show)
        }
    }
}

extension SavedTitle {
    init(item: CatalogItem) {
        self.init(content: .item(item), savedAt: Date())
    }

    /// A video of the classic search that has a page in the catalog is saved as that.
    init(show: MediathekShow) {
        self.init(content: show.catalogItem.map(Content.item) ?? .show(show), savedAt: Date())
    }
}

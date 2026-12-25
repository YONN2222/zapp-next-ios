/// What a kids profile may see. When it is unclear whether something is for children, it stays out.
nonisolated enum KidsRule {
    private static let forbiddenAge = 12
    private static let kidsChannel = "kika"
    private static let kidsGroup = "kids"

    static func allows(_ item: CatalogItem) -> Bool {
        guard isYoungEnough(item) else { return false }
        return item.isForKids == true || ChannelTable.shared.find(name: item.channel ?? "")?.channel == kidsChannel
    }

    /// Episodes do not say that they are for children, but some have a rating of their own.
    static func isYoungEnough(_ item: CatalogItem) -> Bool {
        isYoungEnough(item.minimumAge)
    }

    static func isYoungEnough(_ minimumAge: Int?) -> Bool {
        (minimumAge ?? 0) < forbiddenAge
    }

    static func allows(liveId: String) -> Bool {
        ChannelTable.shared.find(liveId: liveId)?.channel == kidsChannel
    }

    /// Everything in a row of the group for children counts as being for children, also later on its own page.
    static func marked(_ items: [CatalogItem], in row: CatalogRow) -> [CatalogItem] {
        guard row.id == kidsGroup || RowGroups.shared.group(ofTitle: row.title, id: row.id) == kidsGroup else { return items }
        return items.map { item in
            var item = item
            item.isForKids = true
            return item
        }
    }
}

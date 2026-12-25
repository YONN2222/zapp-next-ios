extension Channel {
    /// One of several regions of a broadcaster.
    var isRegional: Bool { !LiveChannels.variants(of: id).isEmpty }
}

/// Which channels a filter of the live page shows. Same groups as on Android.
nonisolated enum LiveChannels {
    /// Variants of one broadcaster that show the same most of the day.
    private static let regions: [[String]] = [
        ["br_nord", "br_sued"],
        ["mdr_sachsen", "mdr_sachsen_anhalt", "mdr_thueringen"],
        ["ndr_hh", "ndr_mv", "ndr_nds", "ndr_sh"],
        ["rbb_berlin", "rbb_brandenburg"],
        ["swr_bw", "swr_rp"]
    ]
    private static let regional = Set(regions.flatMap { $0 } + ["hr", "rb", "sr", "wdr"])
    private static let kids: Set<String> = ["kika"]

    /// All regions of the broadcaster, empty if it has only one programme.
    static func variants(of id: String) -> [String] {
        regions.first { $0.contains(id) } ?? []
    }

    /// `chosen` holds one region per broadcaster, for all others the first one counts.
    static func filtered(_ ids: [String], by filter: LiveFilter, favorites: Set<String>, chosen: Set<String>) -> [String] {
        switch filter {
        case .all:
            ids.filter { id in
                let variants = variants(of: id)
                let visible = ids.filter(variants.contains)
                return visible.isEmpty || id == visible.first(where: chosen.contains) ?? visible[0]
            }
        case .favorites: ids.filter(favorites.contains)
        case .regional: ids.filter(regional.contains)
        case .kids: ids.filter(kids.contains)
        }
    }
}

import Foundation

/// Where one of our channels is found in the ARD programme. Same table as on Android.
nonisolated struct ProgramChannel: Sendable {
    let channel: String
    /// Id of the shows of our regional variant.
    let window: String
    /// Id of the shows all regions share.
    let shared: String

    init(_ channel: String, window: String? = nil, shared: String? = nil) {
        self.channel = channel
        self.window = window ?? channel
        self.shared = shared ?? channel
    }

    /// ZDF and the channels of the parliament are not part of the ARD programme.
    static let byId: [String: ProgramChannel] = [
        "das_erste": ProgramChannel("daserste"),
        "arte": ProgramChannel("arte"),
        "dreisat": ProgramChannel("3sat"),
        "kika": ProgramChannel("kika"),
        "phoenix": ProgramChannel("phoenix"),
        "tagesschau24": ProgramChannel("tagesschau24"),
        "ard_alpha": ProgramChannel("alpha"),
        "zdf_info": ProgramChannel("info"),
        "zdf_neo": ProgramChannel("neo"),
        "one": ProgramChannel("one"),
        "br_nord": ProgramChannel("br"),
        "br_sued": ProgramChannel("br"),
        "hr": ProgramChannel("hr"),
        "mdr_sachsen": ProgramChannel("mdr", window: "mdrs"),
        "mdr_sachsen_anhalt": ProgramChannel("mdr", window: "mdrsa"),
        "mdr_thueringen": ProgramChannel("mdr", window: "mdrth"),
        "ndr_hh": ProgramChannel("ndr", window: "ndrhh"),
        "ndr_mv": ProgramChannel("ndr", window: "ndrmvp"),
        "ndr_nds": ProgramChannel("ndr", window: "ndrnds"),
        "ndr_sh": ProgramChannel("ndr", window: "ndrsh"),
        "rbb_berlin": ProgramChannel("rbb", window: "rbbbe"),
        "rbb_brandenburg": ProgramChannel("rbb", window: "rbbbr"),
        "rb": ProgramChannel("radiobremen"),
        "sr": ProgramChannel("sr"),
        // SWR has no own id for shared shows, they are listed as one of both regions
        "swr_bw": ProgramChannel("swr", window: "swrbw", shared: "swrrp"),
        "swr_rp": ProgramChannel("swr", window: "swrrp", shared: "swrbw"),
        // The one WDR stream shows the window of Cologne
        "wdr": ProgramChannel("wdr", window: "wdrkoel")
    ]

    /// The shows of our variant by their start.
    func broadcasts(in days: [ProgramDay]) -> [Broadcast] {
        let all = days.flatMap { $0.channels[channel] ?? [] }
        let regional = all.filter { $0.window == window }
        let common = all.filter { show in
            show.window == shared && window != shared && !regional.contains { $0.start < show.end && show.start < $0.end }
        }
        // A show on the border of two days is in both
        var starts = Set<Date>()
        return (regional + common).sorted { $0.start < $1.start }.filter { starts.insert($0.start).inserted }
    }
}

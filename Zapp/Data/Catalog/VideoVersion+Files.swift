nonisolated extension VideoVersion {
    /// Files in different sizes, smallest first. `normal` is the largest size that is not yet high quality.
    init(
        label: String, language: String?, files: [(size: Int, url: String)], normal: Int,
        high: ClosedRange<Int>, url_hls: String?
    ) {
        let medium = files.last { $0.size <= normal }?.url ?? files.first?.url
        let low = files.first?.url
        let best = files.last { high.contains($0.size) }?.url
        self.init(
            label: label, language: language, url_video: medium ?? "", url_video_low: low == medium ? nil : low,
            url_video_hd: best == medium ? nil : best, url_hls: url_hls
        )
    }
}

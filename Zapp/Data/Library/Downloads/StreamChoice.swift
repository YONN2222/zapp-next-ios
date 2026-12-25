import AVFoundation
import CoreMedia

/// Which parts of a stream are stored.
enum StreamChoice {
    struct Size {
        let height: CGFloat
        var isH265 = false
        let bitRate: Double

        /// Old devices can not play H.265.
        var rank: (CGFloat, Int, Double) { (height, isH265 ? 0 : 1, bitRate) }
    }

    /// The best variant that is not larger than the quality allows, or the smallest one.
    static func variant(of variants: [AVAssetVariant], for quality: MediathekShow.Quality) -> AVAssetVariant? {
        // Broadcasters also list forms of H.265 that Apple devices do not play
        let playable = variants.filter { variant in
            let codecs = variant.videoAttributes?.codecTypes ?? []
            return !codecs.isEmpty && codecs.allSatisfy { [kCMVideoCodecType_H264, kCMVideoCodecType_HEVC].contains($0) }
        }
        let sizes = playable.map { variant in
            Size(
                height: variant.videoAttributes?.presentationSize.height ?? 0,
                isH265: variant.videoAttributes?.codecTypes.contains(kCMVideoCodecType_HEVC) == true,
                bitRate: variant.averageBitRate ?? variant.peakBitRate ?? 0
            )
        }
        return index(of: sizes, for: quality).map { playable[$0] }
    }

    static func index(of sizes: [Size], for quality: MediathekShow.Quality) -> Int? {
        let maximumHeight: CGFloat = switch quality {
        case .low: 480
        case .medium: 720
        case .high: 1080
        }
        let ascending = sizes.indices.sorted { sizes[$0].rank < sizes[$1].rank }
        return ascending.last { sizes[$0].height <= maximumHeight } ?? ascending.first
    }

    /// The sound the player starts with, once with each of the subtitles.
    static func selections(of asset: AVURLAsset, prefersOriginal: Bool) async throws -> [AVMediaSelection] {
        let preferred = try await asset.load(.preferredMediaSelection)
        guard let withSound = preferred.mutableCopy() as? AVMutableMediaSelection else { return [preferred] }

        if let sounds = try await asset.loadMediaSelectionGroup(for: .audible) {
            let all = [sounds.defaultOption].compactMap { $0 } + sounds.options
            let normal = all.filter { !$0.hasMediaCharacteristic(.describesVideoForAccessibility) }
            let original = prefersOriginal ? normal.first { VideoLanguage.isForeign($0.extendedLanguageTag) } : nil
            if let sound = original ?? normal.first(where: { VideoLanguage.isGerman($0.extendedLanguageTag) }) {
                withSound.select(sound, in: sounds)
            }
        }
        guard let subtitles = try await asset.loadMediaSelectionGroup(for: .legible), !subtitles.options.isEmpty else {
            return [withSound]
        }
        return subtitles.options.compactMap { subtitle in
            let selection = withSound.mutableCopy() as? AVMutableMediaSelection
            selection?.select(subtitle, in: subtitles)
            return selection
        }
    }
}

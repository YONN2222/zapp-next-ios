import Foundation

/// The same picture in all sizes that its server offers. The sources only store one address.
nonisolated enum PictureSizes {
    /// Smaller than the space is not visible, larger only takes longer.
    private static let sharpEnough = 0.85

    /// The smallest size that is sharp in a space with this many real pixels. The given one for servers nobody knows.
    static func address(_ url: URL, pixelWidth: Double, isOneStepSmaller: Bool = false) -> URL {
        let sizes = sizes(of: url)
        guard !sizes.isEmpty else { return url }
        let index = sizes.firstIndex { Double($0.width) >= pixelWidth * sharpEnough } ?? sizes.count - 1
        return sizes[isOneStepSmaller ? max(0, index - 1) : index].address
    }

    /// The others that may already be stored, the largest one first.
    static func smaller(than url: URL) -> [URL] {
        let addresses = sizes(of: url).map(\.address)
        return addresses.prefix { $0 != url }.reversed()
    }

    /// How many pixels of it fill the width of a phone, where the large picture stands upright.
    static func widthOnPhone(poster: URL?, landscape: URL?) -> Int {
        if let poster {
            // Of the posters without sizes those of ORF are the largest
            return sizes(of: poster).last?.width ?? (poster.host() == "api-tvthek.orf.at" ? 640 : 300)
        }
        // Only the middle of a 16:9 picture is visible in 3:4
        return (landscape.flatMap { sizes(of: $0).last?.width } ?? 0) * 27 / 64
    }

    /// The smallest one first.
    private static func sizes(of url: URL) -> [(width: Int, address: URL)] {
        let address = url.absoluteString
        switch url.host() {
        case "api.ardmediathek.de":
            return sizes([240, 360, 480, 640, 960], in: address, replacing: #/(?<before>[?&]w=)\d+/#) { "\($0)" }
        case "www.zdf.de":
            // Not every picture has the largest size, only an address of that size tells
            let widths = [384, 768, 1280] + (address.contains("~1920x") ? [1920] : [])
            return sizes(widths, in: address, replacing: #/(?<before>~)\d+x\d+/#) { "\($0)x\($0 * 9 / 16)" }
        case "il.srgssr.ch":
            return sizes([480, 960], in: address, replacing: #/(?<before>[?&]width=)\d+/#) { "\($0)" }
        case "api-cdn.arte.tv":
            // The server knows only one size of the posters
            if address.contains("/300x450") { return [] }
            let heights = [384: 216, 480: 270, 620: 350, 768: 432, 940: 530, 1280: 720]
            return sizes(heights.keys.sorted(), in: address, replacing: #/(?<before>/)\d+x\d+/#) { "\($0)x\(heights[$0] ?? 0)" }
        default:
            return []
        }
    }

    private static func sizes(
        _ widths: [Int], in address: String, replacing part: Regex<(Substring, before: Substring)>, text: (Int) -> String
    ) -> [(width: Int, address: URL)] {
        guard let found = address.firstMatch(of: part) else { return [] }
        return widths.compactMap { width in
            URL(string: address.replacingCharacters(in: found.range, with: found.before + text(width))).map { (width, $0) }
        }
    }
}

nonisolated extension PictureSource {
    func sized(for width: CGFloat, scale: CGFloat, isOneStepSmaller: Bool) -> PictureSource {
        guard case .image(let url) = self, width > 0 else { return self }
        return .image(PictureSizes.address(url, pixelWidth: width * scale, isOneStepSmaller: isOneStepSmaller))
    }
}

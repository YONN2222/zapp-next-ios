import AVFoundation
import UIKit

/// A picture out of a video, for shows of the classic search that have no image of their own.
nonisolated enum VideoFrame {
    /// Not the very beginning, that is often black. Short videos end before the later ones.
    private static let candidateSeconds: [Double] = [15, 60, 5, 0]

    @concurrent
    static func jpegData(of video: URL) async throws -> Data {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: video))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 1280, height: 720)

        var lastError: any Error = CocoaError(.fileReadCorruptFile)
        for seconds in candidateSeconds {
            try Task.checkCancellation()
            do {
                let frame = try await generator.image(at: CMTime(seconds: seconds, preferredTimescale: 600)).image
                if let data = UIImage(cgImage: frame).jpegData(compressionQuality: 0.85) { return data }
            } catch {
                lastError = error
            }
        }
        throw lastError
    }
}

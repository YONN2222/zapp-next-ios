import OSLog
import SwiftUI

/// A picture that fills its frame, with a quiet surface until it is loaded.
struct CatalogImage: View {
    let source: PictureSource?
    var alignment: Alignment = .center
    /// Can be read until the picture is there.
    var title: String?
    /// Also large if the user saves data.
    var isMainPicture = false
    /// How much of its width is visible, the rest is cut off at the sides.
    var visibleShare: CGFloat = 1

    init(url: URL?, alignment: Alignment = .center, title: String? = nil, isMainPicture: Bool = false, visibleShare: CGFloat = 1) {
        source = url.map(PictureSource.image)
        self.alignment = alignment
        self.title = title
        self.isMainPicture = isMainPicture
        self.visibleShare = visibleShare
    }

    /// For shows without an image.
    init(frameOfVideo url: URL?) {
        source = url.map(PictureSource.videoFrame)
    }

    var body: some View {
        Color.zappSurface
            .overlay {
                GeometryReader { geometry in
                    LoadedPicture(source: source, width: geometry.size.width / visibleShare, title: title, isMainPicture: isMainPicture)
                        .frame(width: geometry.size.width, height: geometry.size.height, alignment: alignment)
                }
                // The hidden edges of the image would take taps meant for its neighbours
                .allowsHitTesting(false)
            }
            .clipped()
            .accessibilityHidden(true)
    }
}

private struct LoadedPicture: View {
    @Environment(\.displayScale) private var displayScale
    @Environment(\.pictureLoader) private var loader
    @Environment(\.isTitleBelow) private var isTitleBelow
    let source: PictureSource?
    let width: CGFloat
    let title: String?
    let isMainPicture: Bool
    /// Stays until the next one is there.
    @State private var loaded: UIImage?
    @State private var hasFailed = false

    private struct Wanted: Equatable {
        let source: PictureSource?
        let pixelWidth: Int
    }

    private var wanted: Wanted {
        Wanted(
            source: source?.sized(for: width, scale: displayScale, isOneStepSmaller: NetworkMonitor.shared.savesData && !isMainPicture),
            pixelWidth: PictureLoader.pixelWidth(width, scale: displayScale)
        )
    }

    var body: some View {
        ZStack {
            // Read here and not in the task, so a known picture is there from the first moment on
            if let picture = wanted.source.flatMap({ loader.inMemory($0, pixelWidth: wanted.pixelWidth) }) ?? loaded {
                Image(uiImage: picture).resizable().scaledToFill()
            } else if source == nil {
                Image(systemName: "play.tv").foregroundStyle(Color.zappSecondaryText)
            } else if case .videoFrame = source {
                // Takes seconds, and some videos have none
                if hasFailed {
                    Image(systemName: "play.tv").foregroundStyle(Color.zappSecondaryText)
                } else {
                    ProgressView()
                }
            } else if let title, !isTitleBelow {
                Text(title)
                    .font(.barlow(.subheadline, .semibold))
                    .foregroundStyle(Color.zappSecondaryText)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.7)
                    .padding(10)
            }
        }
        .task(id: wanted) { await load(wanted) }
    }

    private func load(_ wanted: Wanted) async {
        guard let source = wanted.source, wanted.pixelWidth > 0 else {
            loaded = nil
            return
        }
        if let known = loader.inMemory(source, pixelWidth: wanted.pixelWidth) {
            loaded = known
            return
        }
        hasFailed = false
        if let stored = await loader.stored(source, pixelWidth: wanted.pixelWidth) {
            if Task.isCancelled { return }
            loaded = stored.picture
            if stored.isComplete { return }
        }
        do {
            let picture = try await loader.picture(source, pixelWidth: wanted.pixelWidth)
            withAnimation(.easeOut(duration: 0.15)) { loaded = picture }
        } catch {
            if Task.isCancelled { return }
            hasFailed = true
            Logger(subsystem: "com.yonn2222.Zapp", category: "CatalogImage")
                .error("No picture from \(source.url.host() ?? ""): \(String(describing: error))")
        }
    }
}

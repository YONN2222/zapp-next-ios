import SwiftUI

extension EnvironmentValues {
    @Entry var pictureLoader = PictureLoader.shared
}

extension View {
    /// Loads pictures that will probably be needed next, as long as this view is on the screen.
    /// `mobileDataLimit` is how many of them are worth it without Wi-Fi or in low data mode.
    func loadsPicturesAhead(_ urls: [URL?], width: CGFloat, mobileDataLimit: Int = 0) -> some View {
        modifier(LoadsPicturesAhead(urls: urls.compactMap { $0 }, width: width, mobileDataLimit: mobileDataLimit))
    }
}

private struct LoadsPicturesAhead: ViewModifier {
    private struct Wanted: Equatable {
        let urls: [URL]
        let pixelWidth: Int
    }

    @Environment(\.displayScale) private var displayScale
    @Environment(\.pictureLoader) private var loader
    let urls: [URL]
    let width: CGFloat
    let mobileDataLimit: Int

    func body(content: Content) -> some View {
        // The same address the card asks for later
        let addresses = urls.map {
            PictureSizes.address($0, pixelWidth: width * displayScale, isOneStepSmaller: NetworkMonitor.shared.savesData)
        }
        let wanted = Wanted(urls: addresses, pixelWidth: PictureLoader.pixelWidth(width, scale: displayScale))
        content.task(id: wanted, priority: .utility) {
            if wanted.pixelWidth > 0 { await load(wanted) }
        }
    }

    private func load(_ wanted: Wanted) async {
        let maximum = NetworkMonitor.shared.savesData ? mobileDataLimit : wanted.urls.count
        let loader = loader
        await withTaskGroup(of: Void.self) { group in
            for url in wanted.urls.prefix(maximum) {
                // Whoever shows the picture in the end tries again if it fails here
                group.addTask { _ = try? await loader.picture(.image(url), pixelWidth: wanted.pixelWidth, isAhead: true) }
            }
        }
    }
}

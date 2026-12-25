import SwiftUI

/// Image of a show from the library: the one of the catalog, or a frame of the video for the classic search.
struct ShowImage: View {
    let show: PersistedMediathekShow

    var body: some View {
        // The picture of a download is also there without internet
        if let thumbnail = show.localThumbnailURL {
            CatalogImage(url: thumbnail)
        } else if let address = show.show.imageUrl {
            CatalogImage(url: URL(string: address))
        } else {
            CatalogImage(frameOfVideo: show.localVideoURL ?? show.show.preferredThumbnailURL)
        }
    }
}

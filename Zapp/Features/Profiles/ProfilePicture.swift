import SwiftUI
import UIKit

/// One of our round characters. The place where it is shown gives the size.
struct ProfilePicture: View {
    let name: String

    var body: some View {
        if let image = Self.image(name) {
            Image(uiImage: image).resizable().scaledToFit().accessibilityHidden(true)
        }
    }

    static func label(_ name: String) -> String {
        String(localized: String.LocalizationValue("avatar_" + name))
    }

    private static let cache = NSCache<NSString, UIImage>()

    private static func image(_ name: String) -> UIImage? {
        if let known = cache.object(forKey: name as NSString) { return known }
        // Another version of the app may know more pictures
        let address = Bundle.main.url(forResource: "avatar_" + name, withExtension: "webp")
            ?? Bundle.main.url(forResource: "avatar_" + Profile.pictures[0], withExtension: "webp")
        guard let address, let image = UIImage(contentsOfFile: address.path) else { return nil }
        cache.setObject(image, forKey: name as NSString)
        return image
    }
}

/// Picture with the name below.
struct ProfileCard<Picture: View>: View {
    let profile: Profile
    @ViewBuilder let picture: Picture

    var body: some View {
        VStack(spacing: 10) {
            picture
            Text(profile.name).font(.barlow(.headline)).lineLimit(1)
        }
        .foregroundStyle(.white)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

import SwiftUI
import UIKit

/// Our font on the text styles of the system, so it grows with the text size of the user.
extension Font {
    enum BarlowWeight: String {
        case regular = "Barlow-Regular"
        case medium = "Barlow-Medium"
        case semibold = "Barlow-SemiBold"
        case condensed = "BarlowCondensed-SemiBold"
    }

    /// The sizes of the system. Titles are condensed and headlines semibold unless a weight is given.
    static func barlow(_ style: Font.TextStyle, _ weight: BarlowWeight? = nil) -> Font {
        let (size, usual): (CGFloat, BarlowWeight) = switch style {
        case .largeTitle: (38, .condensed)
        case .title: (31, .condensed)
        case .title2: (25, .condensed)
        case .title3: (20, .semibold)
        case .headline: (17, .semibold)
        case .callout: (16, .regular)
        case .subheadline: (15, .regular)
        case .footnote: (13, .regular)
        case .caption: (12, .regular)
        case .caption2: (11, .regular)
        default: (17, .regular)
        }
        return .custom((weight ?? usual).rawValue, size: size, relativeTo: style)
    }

    /// The title on the large picture of home.
    static let barlowHero = Font.custom(BarlowWeight.condensed.rawValue, size: 52, relativeTo: .largeTitle)
}

extension UIFont {
    /// Titles of the navigation bar and names of the tabs are drawn by the system.
    static func useBarlowInBars() {
        func barlow(_ weight: Font.BarlowWeight, _ size: CGFloat, _ style: UIFont.TextStyle) -> UIFont {
            let font = UIFont(name: weight.rawValue, size: size) ?? .preferredFont(forTextStyle: style)
            return UIFontMetrics(forTextStyle: style).scaledFont(for: font)
        }
        let bar = UINavigationBar.appearance()
        bar.largeTitleTextAttributes = [.font: barlow(.condensed, 38, .largeTitle)]
        bar.titleTextAttributes = [.font: barlow(.semibold, 17, .headline)]
        UITabBarItem.appearance().setTitleTextAttributes([.font: barlow(.medium, 11, .caption2)], for: .normal)
    }
}

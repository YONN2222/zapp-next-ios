import SwiftUI

extension EnvironmentValues {
    /// Set around a navigation stack, so a cover and its page find each other.
    @Entry var zoomNamespace: Namespace.ID?
}

extension View {
    /// Belongs around a `NavigationStack` whose covers grow into their page.
    func zoomNavigation() -> some View {
        modifier(ZoomNavigation())
    }

    /// The cover a page grows out of. The id is the one of the library.
    func zoomSource(_ id: String) -> some View {
        modifier(ZoomSource(id: id))
    }

    /// The page that grows out of the cover with the same id and shrinks back into it.
    func zoomDestination(_ id: String) -> some View {
        modifier(ZoomDestination(id: id))
    }
}

private struct ZoomNavigation: ViewModifier {
    @Namespace private var namespace

    func body(content: Content) -> some View {
        content.environment(\.zoomNamespace, namespace)
    }
}

private struct ZoomSource: ViewModifier {
    @Environment(\.zoomNamespace) private var namespace
    let id: String

    func body(content: Content) -> some View {
        if let namespace {
            content.matchedTransitionSource(id: id, in: namespace)
        } else {
            content
        }
    }
}

private struct ZoomDestination: ViewModifier {
    @Environment(\.zoomNamespace) private var namespace
    let id: String

    func body(content: Content) -> some View {
        if let namespace {
            content.navigationTransition(.zoom(sourceID: id, in: namespace))
        } else {
            content
        }
    }
}

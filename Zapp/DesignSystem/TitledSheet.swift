import SwiftUI
import UIKit

extension View {
    /// A sheet of the system with a title and a close button, as high as its content.
    /// The player may only open in `onDismiss`, otherwise it closes with the sheet.
    func titledSheet(
        _ title: LocalizedStringKey,
        isPresented: Binding<Bool>,
        onDismiss: @escaping () -> Void = {},
        @ViewBuilder content: @escaping () -> some View
    ) -> some View {
        sheet(isPresented: isPresented, onDismiss: onDismiss) {
            TitledSheet(title: title, content: content)
        }
    }
}

private struct TitledSheet<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: LocalizedStringKey
    @ViewBuilder let content: () -> Content
    @State private var height: CGFloat = 320

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12, content: content)
                    .frame(maxWidth: .infinity)
                    .padding(20)
            }
            .scrollBounceBehavior(.basedOnSize)
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentSize.height + $0.contentInsets.top } action: { _, height in
                self.height = height
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("close", systemImage: "xmark") { dismiss() }
                        .accessibilityIdentifier("sheet-close")
                }
            }
        }
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
    }
}

extension UIApplication {
    /// A sheet, the settings or the player is above the pages.
    var isPageCovered: Bool {
        connectedScenes.contains { ($0 as? UIWindowScene)?.keyWindow?.rootViewController?.presentedViewController != nil }
    }
}

struct PanelText: View {
    private let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.barlow(.body))
            .foregroundStyle(Color.zappSecondaryText)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

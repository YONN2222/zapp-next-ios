import SwiftUI

extension View {
    /// Asks for a name with an alert of the system.
    func nameAlert(
        _ title: LocalizedStringKey, placeholder: LocalizedStringKey, isPresented: Binding<Bool>, name: String = "",
        onSave: @escaping (String) -> Void
    ) -> some View {
        modifier(NameAlert(title: title, placeholder: placeholder, isPresented: isPresented, name: name, onSave: onSave))
    }
}

private struct NameAlert: ViewModifier {
    let title: LocalizedStringKey
    let placeholder: LocalizedStringKey
    @Binding var isPresented: Bool
    /// What is in the field at first.
    let name: String
    let onSave: (String) -> Void
    @State private var text = ""

    func body(content: Content) -> some View {
        content
            .onChange(of: isPresented) { if isPresented { text = name } }
            .alert(title, isPresented: $isPresented) {
                TextField(placeholder, text: $text)
                Button("cancel", role: .cancel) {}
                Button("save") { onSave(text) }
            }
    }
}

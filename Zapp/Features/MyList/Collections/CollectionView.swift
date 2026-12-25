import SwiftUI

/// Everything of one collection, with its order, name and removal.
struct CollectionView: View {
    @EnvironmentObject private var collections: CollectionStore
    @EnvironmentObject private var navigator: Navigator
    let id: ShowCollection.ID
    let onNavigate: (CatalogRoute) -> Void
    @State private var isRenaming = false
    @State private var asksToDelete = false

    var body: some View {
        let collection = collections.collection(id)
        ScrollView {
            if let collection {
                CardGrid(isPoster: false) {
                    ForEach(collection.sortedShows) { card($0, of: collection) }
                }
                .padding(.bottom, Layout.pageBottomSpacing)
            }
        }
        .overlay {
            if collection?.shows.isEmpty == true { EmptyPage("collection_empty", systemImage: "rectangle.stack") }
        }
        .background(Color.zappBackground)
        .navigationTitle(collection?.name ?? "")
        .toolbar {
            Menu("edit_collection", systemImage: "ellipsis") {
                Picker("sort_order", selection: Binding(get: { collection?.sortOrder }, set: { if let order = $0 { collections.sort(id, by: order) } })) {
                    ForEach(ShowCollection.Order.allCases, id: \.self) { Text($0.label).tag(Optional($0)) }
                }
                Section {
                    Button("rename", systemImage: "pencil") { isRenaming = true }
                    Button("delete_collection", systemImage: "trash", role: .destructive) { asksToDelete = true }
                }
            }
            .accessibilityIdentifier("edit-collection")
            .confirmationDialog("delete_collection", isPresented: $asksToDelete, titleVisibility: .visible) {
                Button("delete_collection", role: .destructive) {
                    // First away from the page, it has nothing to show any more
                    _ = navigator.paths[navigator.selection]?.popLast()
                    collections.delete(id)
                }
            } message: {
                Text("delete_collection_message")
            }
        }
        .nameAlert("edit_collection", placeholder: "collection_name", isPresented: $isRenaming, name: collection?.name ?? "") { name in
            collections.rename(id, to: name)
        }
    }

    @ViewBuilder
    private func card(_ title: SavedTitle, of collection: ShowCollection) -> some View {
        let remove = { collections.toggle(title, in: id) }
        if collection.sortOrder == .manual, let index = collection.shows.firstIndex(where: { $0.id == title.id }) {
            SavedCard(
                title: title, onNavigate: onNavigate, onRemove: remove,
                onMove: { step in collections.move(title.id, to: index + step, in: id) }
            )
            // Held and pulled onto another card
            .draggable(title.id)
            .dropDestination(for: String.self) { showIds, _ in
                guard let showId = showIds.first else { return false }
                collections.move(showId, to: index, in: id)
                return true
            }
        } else {
            SavedCard(title: title, onNavigate: onNavigate, onRemove: remove)
        }
    }
}

private extension ShowCollection.Order {
    var label: String {
        switch self {
        case .added: String(localized: "collection_order_added")
        case .title: String(localized: "collection_order_title")
        case .manual: String(localized: "collection_order_manual")
        }
    }
}

import SwiftUI

/// All collections with a check on those that hold the show, and a new one.
struct AddToCollectionSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var collections: CollectionStore
    let title: SavedTitle
    @State private var isNaming = false

    var body: some View {
        NavigationStack {
            List {
                ForEach(collections.collections) { collection in
                    let isInside = collection.contains(title.id)
                    Button { collections.toggle(title, in: collection.id) } label: {
                        HStack {
                            Text(collection.name)
                            Spacer()
                            if isInside { Image(systemName: "checkmark") }
                        }
                    }
                    .accessibilityAddTraits(isInside ? .isSelected : [])
                }
                Section {
                    Button("new_collection", systemImage: "plus") { isNaming = true }
                        .disabled(collections.isFull)
                        .accessibilityIdentifier("new-collection")
                } footer: {
                    if collections.isFull { Text("collections_full") }
                }
            }
            .foregroundStyle(.primary)
            .nameAlert("new_collection", placeholder: "collection_name", isPresented: $isNaming) { name in
                guard let collection = collections.create(name: name) else { return }
                collections.toggle(title, in: collection.id)
            }
            .navigationTitle("add_to_collection")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

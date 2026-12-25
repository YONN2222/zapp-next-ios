import SwiftUI

/// Above the results of both searches.
struct SaveAsRowButton: View {
    @EnvironmentObject private var store: OwnRowStore
    @Environment(\.pageMargin) private var pageMargin
    let search: OwnRow.Search
    @State private var isNaming = false
    @State private var isFull = false

    var body: some View {
        Button { if store.isFull { isFull = true } else { isNaming = true } } label: {
            Label("save_as_row", systemImage: "plus")
        }
        .chipButton()
        .padding(.horizontal, pageMargin)
        .accessibilityIdentifier("save-as-row")
        .nameAlert("save_as_row", placeholder: "own_row_name", isPresented: $isNaming, name: search.query) { store.add(search, name: $0) }
        .alert("own_rows_full", isPresented: $isFull) {}
    }
}

/// The saved rows on a settings page, to rename and delete them.
struct OwnRowsSection: View {
    @EnvironmentObject private var store: OwnRowStore
    @EnvironmentObject private var collections: CollectionStore
    @State private var edited: OwnRow?

    var body: some View {
        let searches = store.rows.filter { $0.search != nil }
        if !searches.isEmpty || !collections.collections.isEmpty {
            Section {
                ForEach(searches) { row in
                    Button { edited = row } label: {
                        LabeledContent {
                            Image(systemName: "chevron.right")
                        } label: {
                            Text(row.name)
                        }
                    }
                    .accessibilityIdentifier("own-row")
                    .nameAlert(
                        "own_row_name", placeholder: "own_row_name",
                        isPresented: Binding(get: { edited?.id == row.id }, set: { if !$0 { edited = nil } }), name: row.name
                    ) { store.rename(row.id, to: $0) }
                }
                .onDelete { places in places.map { searches[$0].id }.forEach(store.delete) }
                // Each collection can be a row, and counts as an own one
                ForEach(collections.collections) { collection in
                    let isShown = store.row(of: collection.id) != nil
                    Toggle(collection.name, isOn: Binding(get: { isShown }, set: { _ in store.toggle(collection) }))
                        .disabled(!isShown && store.isFull)
                }
                if store.isFull { Text("own_rows_full") }
            } header: {
                Text("own_rows").font(.barlow(.headline))
            }
        }
    }
}

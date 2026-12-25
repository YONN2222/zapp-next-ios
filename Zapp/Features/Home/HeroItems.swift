/// The large images already show these titles, so they do not open a row as well.
func withoutHeroInFront(_ rows: [CatalogRow], hero: [CatalogItem]) -> [CatalogRow] {
    let placesInFront = 2
    let names = Set(hero.map { showName($0.title) })
    return rows.map { row in
        let others = row.items.filter { !names.contains(showName($0.title)) }
        guard others.count >= placesInFront, others.count < row.items.count else { return row }
        let front = Array(others.prefix(placesInFront))
        var row = row
        row.items = front + row.items.filter { !front.contains($0) }
        return row
    }
}

/// Titles for the large images at the top of home: series and films, the broadcasters take turns.
/// Nothing that stands in the first row below, and nothing the user has finished.
/// On phones a small picture would be blown up, those only fill up if there are too few others.
func heroItems(
    from rows: [CatalogRow], firstRow: CatalogRow? = nil, finishedIds: Set<String> = [], country: String? = nil, isOnPhone: Bool = false
) -> [CatalogItem] {
    let minimumItems = 3
    let sharpWidth = 500
    let minimumSeconds = 60 * 60

    let known = Set((firstRow?.items ?? []).map(\.libraryId)).union(finishedIds)
    var shown = ItemCollection()
    let items = (rows.filter(\.isStage) + rows.filter { !$0.isStage && $0.id != firstRow?.id })
        .flatMap(\.items)
        .filter { $0.kind == .series || $0.kind == .video && ($0.durationSeconds ?? 0) >= minimumSeconds }
        .filter { HomeFilter.shared.reason(against: $0, country: country) == nil && !known.contains($0.libraryId) }
        .filter { shown.add($0) }

    guard isOnPhone else { return takingTurns(items) }

    let width = { (item: CatalogItem) in PictureSizes.widthOnPhone(poster: item.portraitImageUrl, landscape: item.landscapeImageUrl) }
    let sharp = takingTurns(items.filter { width($0) >= sharpWidth })
    let others = Dictionary(grouping: items.filter { width($0) < sharpWidth }, by: width).sorted { $0.key > $1.key }.flatMap(\.value)
    return sharp + others.prefix(max(0, minimumItems - sharp.count))
}

private func takingTurns(_ items: [CatalogItem]) -> [CatalogItem] {
    let maximumItems = 5
    let maximumPerBroadcaster = 3

    var choices: [[CatalogItem]] = []
    for item in items {
        if let index = choices.firstIndex(where: { $0[0].source == item.source }) {
            choices[index].append(item)
        } else {
            choices.append([item])
        }
    }
    // Posters fill the large image of phones without being cut off
    let chosen = choices.map { items in
        Array((items.filter { $0.portraitImageUrl != nil } + items.filter { $0.portraitImageUrl == nil }).prefix(maximumPerBroadcaster))
    }
    return Array(interleave(chosen).prefix(maximumItems))
}

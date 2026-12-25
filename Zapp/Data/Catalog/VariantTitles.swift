import Foundation

private nonisolated var variantMarker: some RegexComponent {
    #/\((mit )?(Audiodeskription|Gebärdensprache|Hörfassung|Klare Sprache|Originalversion|OV|OmU)\b[^)]*\)/#.ignoresCase()
}

/// Audio description, sign language and so on are chosen in the player, never as own cards.
nonisolated func isVariantTitle(_ title: String) -> Bool {
    title.contains(variantMarker)
}

/// Titles are compared without case, spaces around them and additions like "(OV)".
nonisolated func comparedTitle(_ title: String) -> String {
    // Searching for the additions takes much longer than everything else
    let plain = title.contains("(") ? title.replacing(variantMarker, with: "") : title
    return plain.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
}

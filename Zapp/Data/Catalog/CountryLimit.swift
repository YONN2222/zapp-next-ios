/// Where a video can not be played, as far as the lists of a source tell. Codes like "DE".
nonisolated struct CountryLimit: Codable, Hashable, Sendable {
    /// Nil if the source only names a region whose countries are not known.
    var allowed: Set<String>?
    var excluded: Set<String> = []

    /// An unknown country is never blocked, playing still finds out.
    func blocks(_ country: String?) -> Bool {
        guard let country else { return false }
        return excluded.contains(country) || allowed?.contains(country) == false
    }
}

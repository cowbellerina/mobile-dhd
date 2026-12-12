import Observation

/// The saved addresses of nearby gates, for the Local list of the Cartouche tab.
@Observable
@MainActor
final class LocalCartoucheViewModel {
    private(set) var entries: LocalCartouche = []
    private let storage: LocalCartoucheStorage

    init(storage: LocalCartoucheStorage) {
        self.storage = storage
    }

    /// Reloads from storage. An unreadable Local Cartouche shows as empty (and is logged).
    func load() {
        entries = storage.loadOrEmpty()
    }

    /// Entries whose name or any glyph name contains `query`, ignoring case and diacritics. All of them for a blank
    /// query.
    func entries(matching query: String) -> LocalCartouche {
        let query = query.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return entries }
        return entries.filter { entry in
            entry.name.localizedStandardContains(query)
                || entry.dialingSequence.contains { Glyph.named($0)?.name.localizedStandardContains(query) == true }
        }
    }

    func delete(_ entry: LocalCartoucheEntry) {
        do {
            try storage.delete(id: entry.id)
        } catch {
            Log.storage.error("Failed to delete gate: \(error.localizedDescription, privacy: .public)")
        }
        load()
    }
}

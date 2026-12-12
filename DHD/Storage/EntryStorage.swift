import Foundation

/// Persists a list of entries as a JSON file: the phone Cartouche and the Local Cartouche. Replaces the Expo app's
/// AsyncStorage-based `StorageService`.
struct EntryStorage<Entry: Codable & Identifiable & Sendable>: Sendable where Entry.ID == String {
    let fileURL: URL

    /// Whether the list has ever been saved (an empty saved list still exists).
    var exists: Bool {
        FileManager.default.fileExists(atPath: fileURL.path(percentEncoded: false))
    }

    /// - Throws: If the file exists but can't be read or decoded.
    func load() throws -> [Entry] {
        guard exists else { return [] }
        let data = try Data(contentsOf: fileURL)
        return try JSONDecoder().decode([Entry].self, from: data)
    }

    /// Loads the list for read-only use, logging and returning an empty list on failure.
    func loadOrEmpty() -> [Entry] {
        do {
            return try load()
        } catch {
            Log.storage.error("Failed to load entries from \(fileURL.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)")
            return []
        }
    }

    func save(_ entries: [Entry]) throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let data = try JSONEncoder().encode(entries)
        try data.write(to: fileURL, options: .atomic)
    }

    /// Appends an entry. Uses the throwing `load()` so an unreadable file is never overwritten.
    func add(_ entry: Entry) throws {
        try save(load() + [entry])
    }

    func delete(id: String) throws {
        try save(load().filter { $0.id != id })
    }
}

/// Gate addresses saved to phone contacts.
typealias CartoucheStorage = EntryStorage<CartoucheEntry>
/// Gate addresses of nearby gates, dialed device to device.
typealias LocalCartoucheStorage = EntryStorage<LocalCartoucheEntry>

extension EntryStorage where Entry == CartoucheEntry {
    /// UI tests set this environment variable to a scratch file to start from a known state.
    static var overridePath: String? { ProcessInfo.processInfo.environment["DHD_CARTOUCHE_FILE"] }

    /// The app's Cartouche.
    static var live: CartoucheStorage {
        CartoucheStorage(fileURL: overridePath.map { URL(filePath: $0) }
            ?? URL.applicationSupportDirectory.appending(path: "cartouche.json"))
    }
}

extension EntryStorage where Entry == LocalCartoucheEntry {
    /// UI tests set this environment variable to a scratch file to start from a known state.
    static var overridePath: String? { ProcessInfo.processInfo.environment["DHD_LOCAL_CARTOUCHE_FILE"] }

    /// The app's Local Cartouche.
    static var live: LocalCartoucheStorage {
        LocalCartoucheStorage(fileURL: overridePath.map { URL(filePath: $0) }
            ?? URL.applicationSupportDirectory.appending(path: "local-cartouche.json"))
    }
}

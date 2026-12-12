import Foundation

/// This phone's gate: its address, an optional name shown to the DHD that dials it, and whether its iris is closed.
struct GateSettings: Codable, Equatable, Sendable {
    var address: DialingSequence
    var name: String
    /// Kept across launches: a closed iris turns dials away until it's opened again.
    var isIrisClosed = false

    /// Seven distinct random glyphs and no name: the gate's address until the user picks one.
    static func random() -> GateSettings {
        GateSettings(address: randomAddress(), name: "")
    }

    /// Seven distinct random glyphs.
    static func randomAddress() -> DialingSequence {
        Glyph.all.shuffled().prefix(DialingConfig.maxSequenceLength).map(\.slug)
    }
}

extension GateSettings {
    private enum CodingKeys: String, CodingKey {
        case address, name, isIrisClosed
    }

    /// Settings saved before the iris was kept decode with the iris open. In an extension, so the memberwise
    /// initializer stays.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        address = try container.decode(DialingSequence.self, forKey: .address)
        name = try container.decode(String.self, forKey: .name)
        isIrisClosed = try container.decodeIfPresent(Bool.self, forKey: .isIrisClosed) ?? false
    }
}

/// Persists `GateSettings` as a JSON file.
struct GateSettingsStore: Sendable {
    let fileURL: URL

    /// UI tests point the app at a scratch file with `DHD_GATE_FILE`.
    static var live: GateSettingsStore {
        GateSettingsStore(fileURL: ProcessInfo.processInfo.environment["DHD_GATE_FILE"].map { URL(filePath: $0) }
            ?? URL.applicationSupportDirectory.appending(path: "gate.json"))
    }

    /// `nil` if nothing is saved yet or the file can't be read (logged).
    func load() -> GateSettings? {
        guard FileManager.default.fileExists(atPath: fileURL.path(percentEncoded: false)) else { return nil }
        do {
            return try JSONDecoder().decode(GateSettings.self, from: Data(contentsOf: fileURL))
        } catch {
            Log.storage.error("Failed to load gate settings: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    func save(_ settings: GateSettings) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try JSONEncoder().encode(settings).write(to: fileURL, options: .atomic)
    }
}

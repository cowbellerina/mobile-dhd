import Foundation

/// A saved address of a nearby gate (another phone in Stargate mode), dialed device to device.
struct LocalCartoucheEntry: Identifiable, Codable, Hashable, Sendable {
    /// Lowercase UUID string, like `CartoucheEntry`.
    let id: String
    let name: String
    let dialingSequence: DialingSequence
}

/// The collection of all saved gate addresses.
typealias LocalCartouche = [LocalCartoucheEntry]

import Observation

/// Picks the gate's address on a DHD of its own: glyphs dial as on the DHD (no repeats, seven at most), and the dome
/// saves. Separate from `DHDViewModel`, so picking never touches what's dialed on the DHD tab.
@Observable
@MainActor
final class GateAddressPickerModel: Identifiable {
    /// Bumped on each successful save, for the haptic.
    private(set) var saves = 0

    var sequence: DialingSequence { session.sequence }
    var isComplete: Bool { session.isComplete }

    @ObservationIgnored private let session = DialingSession()
    @ObservationIgnored private let feedback: any GateFeedback
    @ObservationIgnored private let saveAddress: @MainActor (DialingSequence) throws -> Void

    init(feedback: any GateFeedback, save: @escaping @MainActor (DialingSequence) throws -> Void) {
        self.feedback = feedback
        saveAddress = save
    }

    func glyphTapped(_ slug: String) {
        guard session.dial(slug) else { return }
        feedback.glyphEncoded()
    }

    func clear() {
        session.reset()
    }

    /// Saves a complete address. `false` without seven glyphs, or when saving fails (logged); the picker stays open.
    func save() -> Bool {
        guard session.isComplete else { return false }
        do {
            try saveAddress(session.sequence)
        } catch {
            Log.wormhole.error("Gate address not saved: \(String(describing: error), privacy: .public)")
            return false
        }
        saves += 1
        return true
    }
}

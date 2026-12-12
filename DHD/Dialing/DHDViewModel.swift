import Foundation
import Observation

/// Drives the DHD screen: dialing glyphs, engaging the gate, wormholes to nearby gates, and saving unknown addresses.
/// Replaces the logic in the Expo app's `app/(tabs)/index.tsx`.
@Observable
@MainActor
final class DHDViewModel {
    enum Alert: Equatable {
        case unknownAddress
        case saved(name: String)
        case error(String)
        case gateBusy
        case irisClosed
        /// Offered after a wormhole to a gate that isn't in the Local Cartouche.
        case saveGate(suggestedName: String)

        var title: String {
            switch self {
            case .unknownAddress: "Unknown Address"
            case .saved: "Saved"
            case .error: "Error"
            case .gateBusy: "Gate Busy"
            case .irisClosed: "Iris Closed"
            case .saveGate: "Save Gate Address"
            }
        }

        /// The case without its associated value, to tell which presentation shows it.
        enum Kind { case unknownAddress, saved, error, gateBusy, irisClosed, saveGate }

        var kind: Kind {
            switch self {
            case .unknownAddress: .unknownAddress
            case .saved: .saved
            case .error: .error
            case .gateBusy: .gateBusy
            case .irisClosed: .irisClosed
            case .saveGate: .saveGate
            }
        }

        var message: String {
            switch self {
            case .unknownAddress: "No nearby gate or contact has this address. Save it to a contact to dial them with it."
            case .saved(let name): "\(name) added to Cartouche."
            case .error(let message): message
            case .gateBusy: "Another wormhole is already open to this gate."
            case .irisClosed: "The gate's iris is closed. Try again later."
            case .saveGate: "Save this gate's address to your Cartouche to dial it again?"
            }
        }
    }

    let session = DialingSession()
    var alert: Alert?
    /// The delayed reset after a successful dial. Exposed so tests can await it.
    private(set) var pendingReset: Task<Void, Never>?
    /// A re-dial from the Cartouche in progress. Exposed so tests can await it.
    private(set) var pendingAutoDial: Task<Void, Never>?
    /// True from a dome tap until the dial resolves (the wormhole holds until the reset).
    private(set) var isEngaged = false
    /// Bumped on each established wormhole and each failed dial, to trigger effects and haptics in the view.
    private(set) var wormholes = 0
    private(set) var failedDials = 0
    /// Bumped when a wormhole to a gate shuts down.
    private(set) var shutdowns = 0
    /// The open wormhole to a nearby gate, if any.
    private(set) var wormhole: WormholeSession?
    /// The last dial couldn't search for nearby gates; the unknown-address sheet explains why.
    private(set) var gatesUnreachable = false
    /// Looking for a nearby gate after a dome tap, until it answers or the search gives up.
    private(set) var isDialingGate = false
    /// The address the `.saveGate` prompt is for.
    private(set) var pendingSaveAddress: DialingSequence?

    var isMuted: Bool {
        get { wormhole?.isMuted ?? false }
        set { wormhole?.isMuted = newValue }
    }

    private let dialingService: DialingService
    private let storage: CartoucheStorage
    private let feedback: DHDFeedback
    private let pickContact: @MainActor () async -> PickedContact?
    private let sleep: @Sendable (Duration) async throws -> Void
    private let gateDialer: any GateDialer
    private let localStorage: LocalCartoucheStorage
    private let makeVoice: @MainActor () -> any VoiceChannel
    /// The search for a nearby gate after a dome tap. Until it finishes, even after it's been dropped, the dome
    /// doesn't start another, so two searches never overlap.
    private var gateSearch: Task<GateDialResult, Never>?
    /// Bumped when a gate search is dropped (leaving the tab, ✕), so its result is ignored.
    private var dialGeneration = 0

    /// - Parameter localStorage: The Local Cartouche; defaults to `local-cartouche.json` next to `storage`.
    init(dialingService: DialingService,
         storage: CartoucheStorage,
         feedback: DHDFeedback,
         pickContact: @escaping @MainActor () async -> PickedContact?,
         sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
         gateDialer: (any GateDialer)? = nil,
         localStorage: LocalCartoucheStorage? = nil,
         makeVoice: @escaping @MainActor () -> any VoiceChannel = { SilentVoiceChannel() }) {
        self.dialingService = dialingService
        self.storage = storage
        self.feedback = feedback
        self.pickContact = pickContact
        self.sleep = sleep
        self.gateDialer = gateDialer ?? NoopGateDialer()
        self.localStorage = localStorage ?? LocalCartoucheStorage(
            fileURL: storage.fileURL.deletingLastPathComponent().appending(path: "local-cartouche.json"))
        self.makeVoice = makeVoice
    }

    static func live() -> DHDViewModel {
        let storage = CartoucheStorage.live
        let nearby = !WormholeConfig.isNearbyDisabled
        return DHDViewModel(
            dialingService: DialingService(
                loadCartouche: { storage.loadOrEmpty() },
                openPhone: { await DialingService.openTelURL($0) }
            ),
            storage: storage,
            feedback: LiveDHDFeedback(),
            pickContact: { await ContactPicker.pick() },
            gateDialer: nearby ? MultipeerGateDialer() as any GateDialer : NoopGateDialer(),
            localStorage: .live,
            makeVoice: { nearby ? LiveVoiceChannel() as any VoiceChannel : SilentVoiceChannel() }
        )
    }

    var sequence: DialingSequence { session.sequence }
    var isDomeActive: Bool { session.isComplete }

    func glyphTapped(_ slug: String) {
        guard !isEngaged, pendingAutoDial == nil, session.dial(slug) else { return }
        feedback.glyphEncoded()
    }

    /// Opens a wormhole to a nearby gate with the address, else dials the matching contact, else offers to save the
    /// address. While a wormhole is open, shuts it down.
    func domeTapped() async {
        if wormhole != nil {
            endWormhole()
            return
        }
        guard session.isComplete, !isEngaged, pendingAutoDial == nil, gateSearch == nil else { return }
        isEngaged = true

        let address = session.sequence
        let generation = dialGeneration
        let search = Task { [gateDialer] in await gateDialer.dial(address) }
        gateSearch = search
        isDialingGate = true
        let result = await search.value
        gateSearch = nil
        isDialingGate = false
        guard generation == dialGeneration else {
            // Dropped while searching: the DHD left the tab, or ✕ was tapped.
            if case .connected(let link, _) = result { link.close() }
            return
        }

        switch result {
        case .connected(let link, let gateName):
            await openWormhole(through: link, to: address, gateName: gateName)
        case .busy:
            gateDialFailed(.gateBusy)
        case .irisClosed:
            gateDialFailed(.irisClosed)
        case .notFound, .unavailable:
            if case .unavailable = result { gatesUnreachable = true } else { gatesUnreachable = false }
            await dialContact(address)
        }
    }

    /// Shuts the open wormhole down for both phones (the dome, or End in the wormhole status bar).
    func endWormhole() {
        wormhole?.shutDown()
    }

    /// Leaving the DHD tab or the app: shuts an open wormhole down and drops a gate search in progress.
    func collapseWormhole() {
        if let wormhole {
            wormhole.shutDown()
        } else if gateSearch != nil {
            dropGateSearch()
            isEngaged = false
        }
    }

    /// Cancels the gate search in progress and makes sure its result is ignored.
    private func dropGateSearch() {
        dialGeneration += 1
        gateSearch?.cancel()
        isDialingGate = false
    }

    /// Saves the address from the `.saveGate` prompt to the Local Cartouche.
    func saveGate(name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let address = pendingSaveAddress, !name.isEmpty else { return }
        do {
            try localStorage.add(LocalCartoucheEntry(id: UUID().uuidString.lowercased(), name: name,
                                                     dialingSequence: address))
            pendingSaveAddress = nil
            alert = .saved(name: name)
        } catch {
            Log.storage.error("Failed to save gate: \(error.localizedDescription, privacy: .public)")
            alert = .error("Failed to save address.")
        }
    }

    func discardGateSave() {
        pendingSaveAddress = nil
        alert = nil
    }

    private func openWormhole(through link: any WormholeLink, to address: DialingSequence, gateName: String?) async {
        let wormhole = WormholeSession(role: .dhd, link: link, voice: makeVoice(), gateName: gateName)
        wormhole.onEnd = { [weak self] _ in self?.wormholeEnded(address: address, gateName: gateName) }
        self.wormhole = wormhole
        wormhole.open()
        guard wormhole.isOpen else { return }
        feedback.wormholeEstablished()
        wormholes += 1
        // The voice starts once the kawoosh is over (see `Kawoosh.effectDuration`).
        guard (try? await sleep(.seconds(Kawoosh.effectDuration))) != nil, self.wormhole === wormhole else { return }
        await wormhole.startVoice()
    }

    private func wormholeEnded(address: DialingSequence, gateName: String?) {
        feedback.wormholeShutdown()
        shutdowns += 1
        wormhole = nil
        reset()
        if !localStorage.loadOrEmpty().contains(where: { $0.dialingSequence == address }) {
            pendingSaveAddress = address
            alert = .saveGate(suggestedName: gateName ?? "")
        }
    }

    private func gateDialFailed(_ alert: Alert) {
        feedback.dialFailed()
        failedDials += 1
        isEngaged = false
        self.alert = alert
    }

    private func dialContact(_ address: DialingSequence) async {
        if await dialingService.dial(address) != nil {
            feedback.wormholeEstablished()
            wormholes += 1
            pendingReset = Task { [sleep] in
                try? await sleep(Theme.Timing.resetAfterDial)
                guard !Task.isCancelled else { return }
                self.reset()
            }
        } else {
            feedback.dialFailed()
            failedDials += 1
            isEngaged = false
            alert = .unknownAddress
        }
    }

    /// Picks a contact and saves the current address for it.
    func saveAddress() async {
        guard session.isComplete, let contact = await pickContact() else { return }
        let entry = CartoucheEntry(
            id: UUID().uuidString.lowercased(),
            name: contact.name,
            phoneNumber: contact.phoneNumber,
            dialingSequence: session.sequence
        )
        do {
            try storage.add(entry)
            session.reset()
            alert = .saved(name: entry.name)
        } catch {
            Log.storage.error("Failed to save address: \(error.localizedDescription, privacy: .public)")
            alert = .error("Failed to save address.")
        }
    }

    /// Re-dials a saved address glyph by glyph, like the Expo app's `autoDialSequence`. The user then taps the dome.
    func startAutoDial(_ sequence: DialingSequence) {
        guard SequenceValidation.isValid(sequence) else {
            Log.dialing.error("Ignoring invalid auto-dial sequence of \(sequence.count) glyphs")
            return
        }
        reset()
        pendingAutoDial = Task { await autoDial(sequence) }
    }

    private func autoDial(_ sequence: DialingSequence) async {
        do {
            // Let the tab switch settle before the first glyph.
            try await sleep(Theme.Timing.autoDialStartDelay)
            for (index, slug) in sequence.enumerated() {
                if index > 0 {
                    try await sleep(Theme.Timing.autoDialInterval)
                }
                try Task.checkCancellation()
                if session.dial(slug) {
                    feedback.glyphEncoded()
                }
            }
            pendingAutoDial = nil
        } catch {
            // Cancelled by reset(), which already cleared the state.
        }
    }

    /// Clears the dialed sequence and stops any auto-dial (the ✕ button, or cancelling the save prompt). Does nothing
    /// while a wormhole is open.
    func reset() {
        guard wormhole == nil else { return }
        if gateSearch != nil { dropGateSearch() }
        pendingReset?.cancel()
        pendingReset = nil
        pendingAutoDial?.cancel()
        pendingAutoDial = nil
        isEngaged = false
        session.reset()
    }
}

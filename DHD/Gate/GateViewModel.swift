import AVFoundation
import Observation

/// Drives the Stargate tab: the gate's address, incoming dials, the iris and the open wormhole.
@Observable
@MainActor
final class GateViewModel {
    enum Phase: Equatable, Sendable {
        case idle
        /// A DHD connected; the chevrons are locking.
        case incoming
        case open
        /// A dial hit the closed iris; the chevrons are locking before it's turned away.
        case blocked
    }

    enum AddressError: Error, Equatable {
        /// Not seven distinct known glyphs.
        case invalid
        /// A dial is arriving or a wormhole is open.
        case busy
    }

    private(set) var settings: GateSettings
    private(set) var phase = Phase.idle
    private(set) var lockedChevrons = 0
    private(set) var session: WormholeSession?
    /// Whether the microphone isn't denied. Asking for it waits for the first wormhole, when its use is clear.
    private(set) var microphoneAllowed = true
    private(set) var localNetworkDenied = false
    /// How far the glyph ring has turned, in degrees clockwise. Cumulative (never wrapped), so the view animates each
    /// spin the way it went.
    private(set) var ringAngle = 0.0
    /// The top chevron is engaging on the glyph under it, just before the next chevron lights.
    private(set) var isEngaging = false
    /// Bumped when a wormhole opens and when one shuts down, to trigger effects and haptics in the view.
    private(set) var kawooshes = 0
    private(set) var shutdowns = 0
    /// The chevrons locking for an incoming or blocked dial. Exposed so tests can await it.
    private(set) var pendingSequence: Task<Void, Never>?

    /// What nearby DHDs see: busy unless idle (except while the iris turns a dial away), then the iris.
    var status: GateStatus {
        // A dial turned away by the iris locks its chevrons for a while; other DHDs should still see the iris.
        if phase == .blocked, session == nil, isIrisClosed { return .irisClosed }
        if phase != .idle || session != nil { return .busy }
        return isIrisClosed ? .irisClosed : .available
    }

    /// The address picker is open: the gate doesn't advertise, so no dial arrives for an address about to change.
    private(set) var isEditingAddress = false
    /// Kept in the settings, so it survives a relaunch.
    var isIrisClosed: Bool { settings.isIrisClosed }

    /// Whether the other side of the open wormhole can hear this phone (it can't with the microphone denied).
    var canBeHeard: Bool { session?.canBeHeard ?? true }

    var isMuted: Bool {
        get { session?.isMuted ?? false }
        set { session?.isMuted = newValue }
    }

    @ObservationIgnored private let store: GateSettingsStore
    @ObservationIgnored private let host: any GateHost
    @ObservationIgnored private let feedback: any GateFeedback
    @ObservationIgnored private let makeVoice: @MainActor () -> any VoiceChannel
    /// Whether the microphone isn't denied. Never prompts: `VoiceChannel.start` asks when a wormhole opens.
    @ObservationIgnored private let checkMicrophone: @MainActor () -> Bool
    @ObservationIgnored private let sleep: @Sendable (Duration) async throws -> Void
    /// Whether the Stargate tab is showing, so the gate should advertise.
    @ObservationIgnored private var isActive = false
    /// The link of a dial whose chevrons are still locking.
    @ObservationIgnored private var pendingLink: (any WormholeLink)?
    @ObservationIgnored private var pendingLinkDropped = false

    init(store: GateSettingsStore,
         host: any GateHost,
         feedback: any GateFeedback,
         makeVoice: @escaping @MainActor () -> any VoiceChannel,
         checkMicrophone: @escaping @MainActor () -> Bool,
         sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
        self.store = store
        self.host = host
        self.feedback = feedback
        self.makeVoice = makeVoice
        self.checkMicrophone = checkMicrophone
        self.sleep = sleep
        settings = store.load() ?? .random()
        host.onIncoming = { [weak self] in self?.handle($0) }
        host.onLocalNetworkDenied = { [weak self] in self?.localNetworkDenied = $0 }
    }

    static func live() -> GateViewModel {
        let nearby = !WormholeConfig.isNearbyDisabled
        return GateViewModel(
            store: .live,
            host: nearby ? MultipeerGateHost() as any GateHost : NoopGateHost(),
            feedback: LiveDHDFeedback(),
            makeVoice: { nearby ? LiveVoiceChannel() as any VoiceChannel : SilentVoiceChannel() },
            checkMicrophone: { nearby && AVAudioApplication.shared.recordPermission != .denied }
        )
    }

    // MARK: - Lifecycle

    /// The Stargate tab appeared (or the app came back to it): saves a first address, starts advertising and checks
    /// the microphone without asking for it.
    func appear() async {
        if store.load() == nil {
            saveSettings()
        }
        isActive = true
        advertise()
        microphoneAllowed = checkMicrophone()
    }

    /// The Stargate tab or the app went away: collapses any wormhole and stops advertising.
    func disappear() {
        isActive = false
        pendingSequence?.cancel()
        pendingLinkDropped = true
        pendingLink?.close()
        session?.collapse()
        host.stop()
        returnToIdle()
    }

    // MARK: - Settings

    func setAddress(_ address: DialingSequence) throws {
        guard address.count == DialingConfig.maxSequenceLength, Set(address).count == address.count,
              address.allSatisfy({ Glyph.named($0) != nil }) else { throw AddressError.invalid }
        guard phase == .idle, session == nil else { throw AddressError.busy }
        settings.address = address
        saveSettings()
        advertise()
    }

    /// Opens an address edit: stops advertising until `endAddressEdit()`. The picker's dome saves via `setAddress`.
    func beginAddressEdit() -> GateAddressPickerModel {
        isEditingAddress = true
        host.stop()
        return GateAddressPickerModel(feedback: feedback) { [weak self] address in
            try self?.setAddress(address)
        }
    }

    /// The address picker closed, saved or cancelled: advertises again if the gate is showing.
    func endAddressEdit() {
        isEditingAddress = false
        advertise()
    }

    func setName(_ name: String) {
        settings.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        saveSettings()
    }

    func toggleIris() {
        settings.isIrisClosed.toggle()
        saveSettings()
        if isIrisClosed { feedback.irisClosed() } else { feedback.irisOpened() }
        session?.setIris(closed: isIrisClosed)
        if phase == .idle { advertise() }
    }

    // MARK: - Incoming

    private func handle(_ incoming: GateIncoming) {
        // A dial can still arrive just after advertising stopped (the gate left the screen, or its address is being
        // edited): turn it away.
        guard isActive, !isEditingAddress else {
            if case .connected(let link) = incoming { link.close() }
            return
        }
        switch incoming {
        case .connected(let link):
            guard phase == .idle, session == nil else {
                link.close()
                return
            }
            phase = .incoming
            advertise()
            pendingLink = link
            pendingLinkDropped = false
            link.onEvent = { [weak self] event in
                if event == .disconnected { self?.pendingLinkDropped = true }
            }
            pendingSequence = Task { await self.openWormhole(through: link) }
        case .blocked:
            guard phase == .idle, session == nil else { return }
            phase = .blocked
            // Nothing connects for a blocked dial, so nothing can drop; clear what a previous dial or disappear() left.
            pendingLinkDropped = false
            advertise()
            pendingSequence = Task {
                guard await self.lockChevrons() else { return }
                self.feedback.dialBlocked()
                self.returnToIdle()
            }
        }
    }

    private func openWormhole(through link: any WormholeLink) async {
        guard await lockChevrons(), !pendingLinkDropped else {
            link.close()
            pendingLink = nil
            if isActive { returnToIdle() }
            return
        }
        pendingLink = nil
        let session = WormholeSession(role: .gate, link: link, voice: makeVoice(),
                                      gateName: settings.name.isEmpty ? nil : settings.name)
        session.onEnd = { [weak self] _ in self?.wormholeEnded() }
        self.session = session
        link.send(.hello(gateName: session.gateName))
        session.open()
        if isIrisClosed { session.setIris(closed: true) }
        phase = .open
        kawooshes += 1
        feedback.wormholeEstablished()
        // The voice starts once the kawoosh is over (see `Kawoosh.effectDuration`).
        guard await pause(.seconds(Kawoosh.effectDuration)), self.session === session else { return }
        await session.startVoice()
        // Starting the voice may just have asked for the microphone.
        microphoneAllowed = checkMicrophone()
        pendingSequence = nil
    }

    /// Dials the gate's own address, as in the show: for each glyph the ring spins until it sits under the top
    /// chevron, the top chevron engages, and the next chevron lights. `false` if cancelled or the dial dropped.
    private func lockChevrons() async -> Bool {
        defer { isEngaging = false }
        for (index, slug) in settings.address.prefix(DialingConfig.maxSequenceLength).enumerated() {
            guard Task.isCancelled == false, !pendingLinkDropped else { return false }
            if let cell = GateArtwork.cellAngle(of: slug) {
                ringAngle = Self.spin(from: ringAngle, toCell: cell, clockwise: index.isMultiple(of: 2))
                guard await pause(WormholeConfig.chevronSpin) else { return false }
            }
            isEngaging = true
            guard await pause(WormholeConfig.chevronLockInterval) else { return false }
            isEngaging = false
            lockedChevrons += 1
            feedback.chevronLocked()
        }
        return true
    }

    /// Sleeps; `false` if cancelled or the dial dropped meanwhile.
    private func pause(_ duration: Duration) async -> Bool {
        do {
            try await sleep(duration)
        } catch {
            return false
        }
        return !Task.isCancelled && !pendingLinkDropped
    }

    /// The ring angle that puts the cell at `cell` degrees under the top chevron, reached turning the given way. A
    /// turn under 30° gets a full extra turn, so every spin is visible.
    static func spin(from current: Double, toCell cell: Double, clockwise: Bool) -> Double {
        let target = (-cell).truncatingRemainder(dividingBy: 360)
        var delta = (target - current).truncatingRemainder(dividingBy: 360)
        if clockwise {
            if delta < 0 { delta += 360 }
            if delta < 30 { delta += 360 }
        } else {
            if delta > 0 { delta -= 360 }
            if delta > -30 { delta -= 360 }
        }
        return current + delta
    }

    private func wormholeEnded() {
        feedback.wormholeShutdown()
        shutdowns += 1
        returnToIdle()
    }

    private func returnToIdle() {
        session = nil
        phase = .idle
        lockedChevrons = 0
        isEngaging = false
        pendingSequence = nil
        advertise()
    }

    private func advertise() {
        guard isActive, !isEditingAddress else { return }
        host.start(address: settings.address, status: status)
    }

    private func saveSettings() {
        do {
            try store.save(settings)
        } catch {
            Log.storage.error("Failed to save gate settings: \(error.localizedDescription, privacy: .public)")
        }
    }
}

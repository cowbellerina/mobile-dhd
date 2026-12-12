import Foundation
import Observation

/// One open wormhole, on either phone: carries voice both ways, pauses it while the iris is closed, and ends once.
@Observable
@MainActor
final class WormholeSession {
    enum Role: Sendable { case dhd, gate }

    enum EndReason: Equatable, Sendable {
        /// The DHD shut the wormhole down.
        case shutdown
        /// The connection dropped, or this side left the tab or the app.
        case disconnected
    }

    let role: Role
    let gateName: String?
    private(set) var isOpen = false
    private(set) var canBeHeard = true
    private(set) var isIrisClosed = false
    var isMuted = false {
        didSet { voice.isMuted = isMuted }
    }
    /// Called once, when the wormhole ends.
    @ObservationIgnored var onEnd: (@MainActor (EndReason) -> Void)?

    @ObservationIgnored private let link: any WormholeLink
    @ObservationIgnored private let voice: any VoiceChannel
    @ObservationIgnored private var hasEnded = false

    init(role: Role, link: any WormholeLink, voice: any VoiceChannel, gateName: String?) {
        self.role = role
        self.link = link
        self.voice = voice
        self.gateName = gateName
    }

    /// Opens the wormhole and starts its voice.
    func start() async {
        open()
        await startVoice()
    }

    /// Opens the wormhole: it hears the other phone's controls and ends with it, but carries no voice until
    /// `startVoice()`.
    func open() {
        guard !hasEnded, !isOpen else { return }
        isOpen = true
        link.onEvent = { [weak self] in self?.handle($0) }
    }

    /// Starts the voice both ways (asking for the microphone the first time). Nothing if the wormhole isn't open.
    func startVoice() async {
        guard isOpen, !hasEnded else { return }
        let result = await voice.start { [weak self] in self?.sendPacket($0) }
        // The wormhole may have ended while the voice was starting.
        guard !hasEnded else {
            voice.stop()
            return
        }
        canBeHeard = result == .talkAndListen
        Log.wormhole.info("Wormhole open (\(String(describing: self.role), privacy: .public), \(String(describing: result), privacy: .public))")
    }

    /// Gate side: closes or opens the iris, which pauses audio both ways.
    func setIris(closed: Bool) {
        guard !hasEnded, isIrisClosed != closed else { return }
        isIrisClosed = closed
        link.send(.iris(closed: closed))
    }

    /// DHD side: shuts the wormhole down for both phones.
    func shutDown() {
        guard !hasEnded else { return }
        link.send(.shutdown)
        end(.shutdown)
    }

    /// Either side: this phone leaves; the other side sees the connection drop.
    func collapse() {
        end(.disconnected)
    }

    private func sendPacket(_ packet: Data) {
        guard !hasEnded, !isIrisClosed else { return }
        link.sendAudio(packet)
    }

    private func handle(_ event: WormholeLinkEvent) {
        guard !hasEnded else { return }
        switch event {
        case .audio(let packet):
            if !isIrisClosed { voice.receive(packet) }
        case .control(.iris(let closed)) where role == .dhd:
            isIrisClosed = closed
        case .control(.shutdown) where role == .gate:
            end(.shutdown)
        case .disconnected:
            end(.disconnected)
        case .control:
            Log.wormhole.debug("Ignoring unexpected control message")
        }
    }

    private func end(_ reason: EndReason) {
        guard !hasEnded else { return }
        hasEnded = true
        isOpen = false
        link.onEvent = nil
        voice.stop()
        link.close()
        Log.wormhole.info("Wormhole ended: \(String(describing: reason), privacy: .public)")
        onEnd?(reason)
    }
}

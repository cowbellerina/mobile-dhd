import Foundation
import MultipeerConnectivity

/// A wormhole link over one encrypted `MCSession` with one other phone. Control messages go reliably, voice packets
/// unreliably (`sendAudio` is the only place that decides this).
@MainActor
final class MultipeerLink: WormholeLink {
    var onEvent: (@MainActor (WormholeLinkEvent) -> Void)?
    /// Called once the other phone is connected. Used by the gate host and dialer while connecting.
    var onConnected: (@MainActor () -> Void)?

    let session: MCSession
    private let delegate: SessionDelegate
    private var peer: MCPeerID?
    private var isClosed = false
    /// Stops whatever keeps the connection's radio up; run once, when the link closes. See `keepUntilClosed(_:)`.
    private var stopKeepAlive: (@MainActor () -> Void)?

    init(localPeer: MCPeerID) {
        session = MCSession(peer: localPeer, securityIdentity: nil, encryptionPreference: .required)
        delegate = SessionDelegate()
        delegate.owner = self
        session.delegate = delegate
    }

    func send(_ message: WormholeMessage) {
        send(.control(message), mode: .reliable)
    }

    func sendAudio(_ packet: Data) {
        send(.audio(packet), mode: .unreliable)
    }

    /// Runs `stop` when the link closes (at once if it already has), so whatever keeps the connection up lasts as
    /// long as the link.
    func keepUntilClosed(_ stop: @escaping @MainActor () -> Void) {
        guard !isClosed else {
            stop()
            return
        }
        stopKeepAlive = stop
    }

    func close() {
        guard !isClosed else { return }
        isClosed = true
        onEvent = nil
        onConnected = nil
        session.disconnect()
        let stop = stopKeepAlive
        stopKeepAlive = nil
        stop?()
    }

    private func send(_ frame: WormholeFrame, mode: MCSessionSendDataMode) {
        guard !isClosed, let peer else { return }
        do {
            try session.send(frame.encoded(), toPeers: [peer], with: mode)
        } catch {
            Log.wormhole.error("Send failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    fileprivate func peer(_ peer: MCPeerID, changedTo state: MCSessionState) {
        guard !isClosed else { return }
        switch state {
        case .connected:
            guard self.peer == nil else { return }
            self.peer = peer
            onConnected?()
        case .notConnected:
            guard self.peer == nil || self.peer == peer else { return }
            Log.wormhole.info("Peer disconnected")
            let onEvent = onEvent
            close()
            onEvent?(.disconnected)
        case .connecting:
            break
        @unknown default:
            break
        }
    }

    fileprivate func received(_ data: Data) {
        guard !isClosed else { return }
        switch WormholeFrame(data) {
        case .control(let message): onEvent?(.control(message))
        case .audio(let packet): onEvent?(.audio(packet))
        case nil: Log.wormhole.debug("Dropping an unknown frame")
        }
    }
}

/// Forwards `MCSession` callbacks, which arrive on a private queue, to the link on the main actor.
private final class SessionDelegate: NSObject, MCSessionDelegate, @unchecked Sendable {
    /// Set once, before the session can call back.
    weak var owner: MultipeerLink?

    func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        let peer = UncheckedSendable(value: peerID)
        Task { @MainActor [weak owner] in owner?.peer(peer.value, changedTo: state) }
    }

    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        Task { @MainActor [weak owner] in owner?.received(data) }
    }

    func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String,
                 fromPeer peerID: MCPeerID) {}

    func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String,
                 fromPeer peerID: MCPeerID, with progress: Progress) {}

    func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String,
                 fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}
}

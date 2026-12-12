import Foundation
import MultipeerConnectivity

/// Advertises this phone as a gate: a fingerprint of its address and its status, never the address itself. Accepts
/// connection requests that prove they dialed the address (see `GateHostPolicy`).
@MainActor
final class MultipeerGateHost: GateHost {
    var onIncoming: (@MainActor (GateIncoming) -> Void)?
    var onLocalNetworkDenied: (@MainActor (Bool) -> Void)?

    private let localPeer = MCPeerID(displayName: MultipeerNames.makeDisplayName())
    private let delegate = AdvertiserDelegate()
    private let probe = LocalNetworkProbe()
    private var advertiser: MCNearbyServiceAdvertiser?
    private var address: DialingSequence = []
    private var nonce = ""
    private var status = GateStatus.available
    /// An accepted request that hasn't connected yet. While set, requests from other DHDs are declined.
    private var connecting: MultipeerLink?
    /// The DHD that made the `connecting` request. Its retry replaces that request.
    private var connectingPeer: MCPeerID?

    init() {
        delegate.owner = self
    }

    func start(address: DialingSequence, status: GateStatus) {
        advertiser?.stopAdvertisingPeer()
        self.address = address
        self.status = status
        nonce = GateFingerprint.makeNonce()
        let advert = GateAdvert(address: address, nonce: nonce, status: status)
        let advertiser = MCNearbyServiceAdvertiser(peer: localPeer, discoveryInfo: advert.discoveryInfo,
                                                   serviceType: WormholeConfig.serviceType)
        advertiser.delegate = delegate
        advertiser.startAdvertisingPeer()
        self.advertiser = advertiser
        probe.start { [weak self] denied in self?.onLocalNetworkDenied?(denied) }
        Log.wormhole.info("Advertising gate (\(status.rawValue, privacy: .public))")
    }

    func stop() {
        advertiser?.stopAdvertisingPeer()
        advertiser = nil
        probe.stop()
        connecting?.close()
        connecting = nil
        connectingPeer = nil
        Log.wormhole.info("Stopped advertising")
    }

    fileprivate func invitation(from peer: MCPeerID, context: Data?, respond: @escaping (Bool, MCSession?) -> Void) {
        let pending: GateHostPolicy.Pending = if connecting == nil { .none }
            else if connectingPeer == peer { .fromSamePeer }
            else { .fromAnotherPeer }
        let decision = GateHostPolicy.decide(proof: context, address: address, nonce: nonce,
                                             status: GateHostPolicy.status(status, pending: pending))
        let retry = pending == .fromSamePeer ? " (retry)" : ""
        Log.wormhole.info("Invitation: \(String(describing: decision), privacy: .public)\(retry, privacy: .public)")
        if pending == .fromSamePeer {
            // The DHD gave up on its first attempt and has closed it; drop ours too.
            connecting?.close()
            connecting = nil
            connectingPeer = nil
        }
        switch decision {
        case .accept:
            let link = MultipeerLink(localPeer: localPeer)
            connecting = link
            connectingPeer = peer
            link.onConnected = { [weak self, weak link] in
                guard let self, let link, connecting === link else { return }
                connecting = nil
                connectingPeer = nil
                link.onConnected = nil
                link.onEvent = nil
                onIncoming?(.connected(link))
            }
            link.onEvent = { [weak self, weak link] event in
                guard let self, event == .disconnected, connecting === link else { return }
                connecting = nil
                connectingPeer = nil
            }
            respond(true, link.session)
        case .block:
            respond(false, nil)
            onIncoming?(.blocked)
        case .decline:
            respond(false, nil)
        }
    }

    fileprivate func failedToAdvertise(_ error: Error) {
        Log.wormhole.error("Advertising failed: \(error.localizedDescription, privacy: .public)")
    }
}

/// Forwards advertiser callbacks to the host on the main actor.
private final class AdvertiserDelegate: NSObject, MCNearbyServiceAdvertiserDelegate, @unchecked Sendable {
    /// Set once, before advertising starts.
    weak var owner: MultipeerGateHost?

    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID,
                    withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        let respond = UncheckedSendable(value: invitationHandler)
        let peer = UncheckedSendable(value: peerID)
        Task { @MainActor [weak owner] in
            guard let owner else { return respond.value(false, nil) }
            owner.invitation(from: peer.value, context: context, respond: respond.value)
        }
    }

    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {
        let error = UncheckedSendable(value: error)
        Task { @MainActor [weak owner] in owner?.failedToAdvertise(error.value) }
    }
}

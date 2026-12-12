import Foundation

/// Peer names nearby phones can see: random, never the device's name.
enum MultipeerNames {
    /// `"dhd-"` and 6 random hex characters.
    static func makeDisplayName() -> String {
        "dhd-" + String(GateFingerprint.makeNonce().prefix(6))
    }
}

/// Carries a non-Sendable MultipeerConnectivity value (a peer ID, an invitation handler) from a delegate queue to the
/// main actor. MultipeerConnectivity's objects are thread-safe; they just aren't annotated.
struct UncheckedSendable<Value>: @unchecked Sendable {
    let value: Value
}

/// What a gate does with a connection request.
enum GateHostPolicy {
    enum Decision: Equatable, Sendable {
        case accept
        /// Turned away by the closed iris; the gate's chevrons still lock.
        case block
        case decline
    }

    /// A request must prove it dialed this address under the advertised nonce. Then a closed iris blocks it, a busy
    /// gate declines it, and an available gate accepts it.
    static func decide(proof: Data?, address: DialingSequence, nonce: String, status: GateStatus) -> Decision {
        guard let proof, proof == GateFingerprint.proof(of: address, nonce: nonce) else { return .decline }
        switch status {
        case .available: return .accept
        case .irisClosed: return .block
        case .busy: return .decline
        }
    }

    /// An accepted request that hasn't connected yet, and who made it.
    enum Pending: Sendable {
        case none
        /// The same DHD asking again: its first attempt timed out, so it replaces that one.
        case fromSamePeer
        case fromAnotherPeer
    }

    /// The status a new request is decided under: busy while another DHD's request is still connecting.
    static func status(_ status: GateStatus, pending: Pending) -> GateStatus {
        pending == .fromAnotherPeer ? .busy : status
    }
}

/// Which nearby gate a DHD dials.
enum GateDialerPolicy {
    /// Among gates advertising `address`: an available one, else one with its iris closed, else a busy one.
    static func pick<Peer>(_ found: [(peer: Peer, advert: GateAdvert)],
                           for address: DialingSequence) -> (peer: Peer, advert: GateAdvert)? {
        let matches = found.filter { $0.advert.matches(address) }
        for status in [GateStatus.available, .irisClosed, .busy] {
            if let match = matches.first(where: { $0.advert.status == status }) { return match }
        }
        return nil
    }
}

import Foundation

/// A dial arriving at this gate.
enum GateIncoming {
    /// A DHD dialed this address while the iris was closed: the chevrons lock, but nothing connects.
    case blocked
    /// A DHD dialed this address and is connected.
    case connected(any WormholeLink)
}

/// Advertises this phone as a gate and receives dials. Live: `MultipeerGateHost`.
@MainActor
protocol GateHost: AnyObject {
    var onIncoming: (@MainActor (GateIncoming) -> Void)? { get set }
    /// Reports whether Local Network access is denied, as it becomes known while advertising.
    var onLocalNetworkDenied: (@MainActor (Bool) -> Void)? { get set }
    /// Starts advertising, or restarts with a fresh nonce for a new address or status.
    func start(address: DialingSequence, status: GateStatus)
    func stop()
}

/// A gate host that never advertises. Used when nearby features are disabled (UI tests) and in previews.
@MainActor
final class NoopGateHost: GateHost {
    var onIncoming: (@MainActor (GateIncoming) -> Void)?
    var onLocalNetworkDenied: (@MainActor (Bool) -> Void)?
    func start(address: DialingSequence, status: GateStatus) {}
    func stop() {}
}

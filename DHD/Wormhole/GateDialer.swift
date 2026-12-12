import Foundation

/// What happened when the DHD looked for a nearby gate with the dialed address.
enum GateDialResult: Sendable {
    /// The gate's chevrons locked and it said hello: the wormhole is open.
    case connected(any WormholeLink, gateName: String?)
    case busy
    case irisClosed
    /// No gate with this address in range.
    case notFound
    /// Nearby gates can't be searched (Local Network access is off, or the radio failed).
    case unavailable
}

/// Finds and connects to a nearby gate. Live: `MultipeerGateDialer`.
@MainActor
protocol GateDialer: AnyObject {
    func dial(_ address: DialingSequence) async -> GateDialResult
}

/// A dialer that never finds a gate. Used when nearby features are disabled (UI tests) and in previews.
@MainActor
final class NoopGateDialer: GateDialer {
    func dial(_ address: DialingSequence) async -> GateDialResult { .notFound }
}

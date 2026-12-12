import Foundation

enum WormholeLinkEvent: Equatable, Sendable {
    case control(WormholeMessage)
    case audio(Data)
    /// The other phone is gone: it closed the connection, left the app or moved out of range.
    case disconnected
}

/// The connection to the other phone. Live: MultipeerConnectivity (`MultipeerLink`); in tests, a fake.
@MainActor
protocol WormholeLink: AnyObject, Sendable {
    var onEvent: (@MainActor (WormholeLinkEvent) -> Void)? { get set }
    /// Sends a control message reliably.
    func send(_ message: WormholeMessage)
    /// Sends one voice packet. This is the transport seam: packets go unreliably now (lost ones are skipped); a
    /// reliable stream could replace it without touching anything else.
    func sendAudio(_ packet: Data)
    /// Idempotent. Never reports `.disconnected` for a close it made itself.
    func close()
}

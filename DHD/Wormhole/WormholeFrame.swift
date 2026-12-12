import Foundation

/// Control messages between the two ends of a wormhole, sent reliably.
enum WormholeMessage: Codable, Equatable, Sendable {
    /// Gate → DHD once its chevrons have locked: the wormhole is open.
    case hello(gateName: String?)
    /// Gate → DHD: the iris closed or opened; audio pauses while it's closed.
    case iris(closed: Bool)
    /// DHD → gate: the DHD shut the wormhole down.
    case shutdown
}

/// One unit on the wire: a tag byte, then JSON for a control message or the raw payload for audio.
enum WormholeFrame: Equatable, Sendable {
    case control(WormholeMessage)
    case audio(Data)

    private static let controlTag: UInt8 = 0x01
    private static let audioTag: UInt8 = 0x02

    func encoded() -> Data {
        switch self {
        case .control(let message):
            // Encoding a plain Codable enum can't fail.
            return Data([Self.controlTag]) + ((try? JSONEncoder().encode(message)) ?? Data())
        case .audio(let payload):
            return Data([Self.audioTag]) + payload
        }
    }

    /// `nil` for empty data, an unknown tag or a control message that doesn't decode.
    init?(_ data: Data) {
        guard let tag = data.first else { return nil }
        let body = data.dropFirst()
        switch tag {
        case Self.controlTag:
            guard let message = try? JSONDecoder().decode(WormholeMessage.self, from: Data(body)) else { return nil }
            self = .control(message)
        case Self.audioTag:
            self = .audio(Data(body))
        default:
            return nil
        }
    }
}

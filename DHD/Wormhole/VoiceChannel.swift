import Foundation

enum VoiceStartResult: Equatable, Sendable {
    case talkAndListen
    /// The microphone isn't allowed: the other side can be heard, but not this one.
    case listenOnly
}

/// Microphone, codec and speaker for an open wormhole. Live: `LiveVoiceChannel`.
@MainActor
protocol VoiceChannel: AnyObject {
    /// Starts capture and playback. Each encoded packet is handed to `sendPacket`.
    func start(sendPacket: @escaping @MainActor (Data) -> Void) async -> VoiceStartResult
    /// Plays a packet from the other side.
    func receive(_ packet: Data)
    var isMuted: Bool { get set }
    /// Idempotent.
    func stop()
}

/// A voice channel that neither records nor plays. Used before voice exists and when nearby features are disabled
/// (UI tests).
@MainActor
final class SilentVoiceChannel: VoiceChannel {
    var isMuted = false

    func start(sendPacket: @escaping @MainActor (Data) -> Void) async -> VoiceStartResult { .listenOnly }
    func receive(_ packet: Data) {}
    func stop() {}
}

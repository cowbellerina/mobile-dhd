import Foundation
import os
@testable import DHD

@MainActor
final class FakeLink: WormholeLink {
    var onEvent: (@MainActor (WormholeLinkEvent) -> Void)?
    private(set) var sentMessages: [WormholeMessage] = []
    private(set) var sentAudio: [Data] = []
    private(set) var isClosed = false

    func send(_ message: WormholeMessage) { sentMessages.append(message) }
    func sendAudio(_ packet: Data) { sentAudio.append(packet) }
    func close() { isClosed = true }

    func emit(_ event: WormholeLinkEvent) { onEvent?(event) }
}

@MainActor
final class FakeVoice: VoiceChannel {
    var startResult = VoiceStartResult.talkAndListen
    var isMuted = false
    private(set) var received: [Data] = []
    private(set) var isStarted = false
    private(set) var isStopped = false
    private(set) var sendPacket: (@MainActor (Data) -> Void)?

    func start(sendPacket: @escaping @MainActor (Data) -> Void) async -> VoiceStartResult {
        self.sendPacket = sendPacket
        isStarted = true
        return startResult
    }

    func receive(_ packet: Data) { received.append(packet) }
    func stop() { isStopped = true }

    /// The microphone produced a packet.
    func capture(_ packet: Data) { sendPacket?(packet) }
}

@MainActor
final class FakeGateHost: GateHost {
    var onIncoming: (@MainActor (GateIncoming) -> Void)?
    var onLocalNetworkDenied: (@MainActor (Bool) -> Void)?
    private(set) var starts: [(address: DialingSequence, status: GateStatus)] = []
    private(set) var stopped = false

    func start(address: DialingSequence, status: GateStatus) {
        starts.append((address, status))
        stopped = false
    }

    func stop() { stopped = true }

    func incoming(_ incoming: GateIncoming) { onIncoming?(incoming) }
    func reportLocalNetwork(denied: Bool) { onLocalNetworkDenied?(denied) }
}

@MainActor
final class GateFeedbackSpy: GateFeedback {
    enum Event: Equatable { case chevron, wormhole, shutdown, blocked, irisClosed, irisOpened, glyph }
    private(set) var events: [Event] = []

    func glyphEncoded() { events.append(.glyph) }

    func chevronLocked() { events.append(.chevron) }
    func wormholeEstablished() { events.append(.wormhole) }
    func wormholeShutdown() { events.append(.shutdown) }
    func dialBlocked() { events.append(.blocked) }
    func irisClosed() { events.append(.irisClosed) }
    func irisOpened() { events.append(.irisOpened) }
}

/// A `sleep` that returns at once, except the `suspendAt`-th call, which waits until `release()`.
@MainActor
final class ManualSleeper {
    var suspendAt: Int?
    private(set) var calls = 0
    private var continuation: CheckedContinuation<Void, Never>?

    var isSuspended: Bool { continuation != nil }

    func sleep() async {
        calls += 1
        guard calls == suspendAt else { return }
        await withCheckedContinuation { continuation = $0 }
    }

    func release() {
        continuation?.resume()
        continuation = nil
    }

    /// Waits until the suspending call is reached.
    func waitUntilSuspended() async {
        while !isSuspended { await Task.yield() }
    }
}

@MainActor
final class FakeGateDialer: GateDialer {
    var result = GateDialResult.notFound
    /// When set, `dial` waits until `release(_:)`.
    var suspends = false
    private(set) var dialed: [DialingSequence] = []
    private var continuation: CheckedContinuation<GateDialResult, Never>?

    /// Whether the dialing task was cancelled while suspended. Set synchronously from the cancellation handler.
    private let cancelled = OSAllocatedUnfairLock(initialState: false)
    var wasCancelled: Bool { cancelled.withLock { $0 } }

    func dial(_ address: DialingSequence) async -> GateDialResult {
        dialed.append(address)
        guard suspends else { return result }
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation = $0 }
        } onCancel: { [cancelled] in
            cancelled.withLock { $0 = true }
        }
    }

    func release(_ result: GateDialResult) {
        continuation?.resume(returning: result)
        continuation = nil
    }

    func waitUntilSuspended() async {
        while continuation == nil { await Task.yield() }
    }
}

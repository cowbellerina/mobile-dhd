import Foundation

/// Puts voice packets back in order and smooths out uneven arrival. Playback pops one packet per packet duration.
/// A missing packet becomes one packet of silence, after which playback carries on from the oldest packet waiting
/// (so a long gap, such as a closed iris, costs one packet). A packet that arrives after its turn is dropped, and a
/// backlog beyond `maxBacklog` is trimmed so delay can't build up.
struct JitterBuffer {
    /// Packets held before playback starts, and what a backlog is trimmed back to.
    let depth: Int
    /// The most packets held before the oldest are skipped.
    var maxBacklog: Int { depth + 3 }
    private var packets: [UInt16: Data] = [:]
    /// The next sequence number to play; `nil` until the buffer first fills.
    private var next: UInt16?

    init(depth: Int = 3) {
        self.depth = depth
    }

    mutating func push(_ payload: Data, sequence: UInt16) {
        if let next, Self.isBefore(sequence, next) { return }
        packets[sequence] = payload
        if packets.count > maxBacklog {
            while packets.count > depth, let oldest = oldest() {
                packets[oldest] = nil
            }
            next = oldest()
        }
    }

    /// The next packet to play, or `nil` for silence (still filling, lost packet, or nothing arrived yet).
    mutating func pop() -> Data? {
        if next == nil {
            guard packets.count >= depth else { return nil }
            next = oldest()
        }
        guard let expected = next else { return nil }
        if let packet = packets.removeValue(forKey: expected) {
            next = expected &+ 1
            return packet
        }
        // Missing: if later packets are waiting, skip to the oldest of them; otherwise wait for it.
        if let oldest = oldest() { next = oldest }
        return nil
    }

    private func oldest() -> UInt16? {
        packets.keys.min { Self.isBefore($0, $1) }
    }

    /// Sequence order with wrap-around: `a` comes before `b` if it's less than half the range behind.
    private static func isBefore(_ a: UInt16, _ b: UInt16) -> Bool {
        Int16(bitPattern: a &- b) < 0
    }
}

import Foundation

/// Device-to-device wormhole constants.
enum WormholeConfig {
    /// MultipeerConnectivity service type (Bonjour `_dhd-gate._tcp` / `_udp`, listed in Info.plist).
    static let serviceType = "dhd-gate"
    /// How long the DHD looks for a gate before falling back to the phone Cartouche.
    static let searchTimeout: Duration = .seconds(2)
    /// From an invitation to a connected session. Over peer-to-peer Wi-Fi a few meters apart, an attempt sometimes
    /// stalls halfway and never connects, while a fresh one gets through, so the DHD gives up on it early and tries
    /// again.
    static let connectAttemptTimeout: Duration = .seconds(8)
    /// How many times the DHD invites the gate before it gives up on it.
    static let connectAttempts = 3
    /// The pause between attempts, so the gate's latest advertisement can arrive.
    static let connectRetryPause: Duration = .milliseconds(500)
    /// From a connected session to the gate's hello, sent once its chevrons have locked: seven spins and locks
    /// (about 8 s) with room to spare.
    static let helloTimeout: Duration = .seconds(15)
    /// The gate's glyph ring turning to the next glyph of an incoming dial.
    static let chevronSpin: Duration = .milliseconds(900)
    /// The top chevron engaging on that glyph, before the next chevron lights.
    static let chevronLockInterval: Duration = .milliseconds(250)

    /// How long a gate takes to lock its chevrons for a dial of `glyphs` glyphs: a spin and a lock for each, seven at
    /// most. A DHD dialing a closed iris waits this long before it reports the iris, in step with the gate.
    static func chevronLocking(glyphs: Int) -> Duration {
        (chevronSpin + chevronLockInterval) * min(glyphs, DialingConfig.maxSequenceLength)
    }
}

extension WormholeConfig {
    /// UI tests set `DHD_DISABLE_NEARBY=1`: nothing advertises or browses, voice is silent and the microphone counts
    /// as denied without a prompt.
    static var isNearbyDisabled: Bool {
        ProcessInfo.processInfo.environment["DHD_DISABLE_NEARBY"] == "1"
    }
}

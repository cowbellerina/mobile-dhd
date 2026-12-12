import SwiftUI

/// The kawoosh's timing: the unstable vortex bursts out of the forming wormhole and is drawn back into it (the Blender
/// render played by `KawooshView`), and the pool it leaves keeps surging for a moment before it settles.
enum Kawoosh {
    /// Seconds from the burst until the plume is back in the pool: the length of `Kawoosh.mov`.
    static let duration: TimeInterval = 1.7
    /// How far the plume may reach, in lip radii: past the lip and over the ring, as if coming at the viewer. The
    /// render frames a square this far from the gate's centre.
    static let reach: CGFloat = 1.45
    /// The pool surges at full strength while the plume is out, then settles over `surgeFade`.
    static let surgeHold: TimeInterval = 0.6
    static let surgeFade: TimeInterval = 2.6
    /// The length of its sound, Kawoosh-1.wav.
    static let soundDuration: TimeInterval = 4.42

    /// Seconds from the burst until the kawoosh is over: the plume gone, the pool settled and the sound finished.
    /// Both phones start the wormhole's voice only then: starting it stalls the animations for a moment, and the
    /// microphones would pick up the sound and send it to the other phone.
    static var effectDuration: TimeInterval { max(duration, surgeHold + surgeFade, soundDuration) }

    /// The pool's aftershock `elapsed` seconds after it forms: 1, then easing to 0.
    static func surge(after elapsed: TimeInterval) -> Double {
        let settled = min(max((elapsed - surgeHold) / surgeFade, 0), 1)
        return 1 - settled * settled * (3 - 2 * settled)
    }
}

import SwiftUI

/// The pool's light on the gate, drawn by the `gateLight` shader: a blue glow and caustics on the stone around the
/// lip, brighter while the pool surges. Size it like the gate and mask it to the gate's stone. Holds still with
/// Reduce Motion.
struct GateLightView: View {
    /// The lip's radius as a fraction of this view's half-width.
    let lip: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date.now

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: reduceMotion)) { context in
            let elapsed = context.date.timeIntervalSince(start)
            let strength = reduceMotion ? 1 : 1 + 0.5 * Kawoosh.surge(after: elapsed)
            Rectangle()
                .colorEffect(ShaderLibrary.gateLight(.boundingRect, .float(lip), .float(reduceMotion ? 7 : elapsed),
                                                     .float(strength)))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

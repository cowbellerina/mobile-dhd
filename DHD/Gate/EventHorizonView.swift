import SwiftUI

/// The open wormhole's pool, drawn by the `eventHorizon` shader: steel-blue light, brightest at the centre, its surface
/// a choppy sea glinting where the crests catch the light. The water is whipped up as the pool forms (the kawoosh's
/// aftershock). Holds still with Reduce Motion.
struct EventHorizonView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date.now

    var body: some View {
        // 60 fps is plenty for the water, and halves the shading on 120 Hz screens, where the pool can be large.
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: reduceMotion)) { context in
            let elapsed = context.date.timeIntervalSince(start)
            // A fixed moment under Reduce Motion.
            let time = reduceMotion ? 7 : elapsed
            Circle()
                .colorEffect(ShaderLibrary.eventHorizon(.boundingRect, .float(time),
                                                        .float(reduceMotion ? 0 : Kawoosh.surge(after: elapsed))))
        }
        .accessibilityHidden(true)
    }
}

#Preview {
    EventHorizonView()
        .frame(width: 300, height: 300)
        .background(.black)
}

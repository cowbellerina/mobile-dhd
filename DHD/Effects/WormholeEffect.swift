import SwiftUI

/// The flash as a wormhole forms: each time `trigger` changes, a blue-white flash blooms from `origin` and a ring of
/// light runs out from it. Reduce Motion keeps only a short, still flash.
///
/// The content doesn't jolt: scaling a view drawn by a shader (the event horizon, the kawoosh) makes SwiftUI shade it
/// in the wrong coordinates for the length of the animation.
struct WormholeEffect: ViewModifier {
    /// Where the wormhole forms, in the content's coordinates.
    let origin: CGPoint
    /// Radius of the flash at full bloom; the ring travels to twice this.
    let radius: CGFloat
    let trigger: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let reduceMotion = reduceMotion, origin = origin, radius = radius
        return content
            .overlay {
                Color.clear
                    .keyframeAnimator(initialValue: Burst(), trigger: trigger) { view, burst in
                        view.overlay { BurstView(burst: burst, origin: origin, radius: radius, reduceMotion: reduceMotion) }
                    } keyframes: { _ in
                        KeyframeTrack(\.flash) {
                            MoveKeyframe(0)
                            LinearKeyframe(0.7, duration: 0.08)
                            // From rest: a cubic keyframe otherwise inherits the ramp's speed and overshoots.
                            CubicKeyframe(0, duration: 1.1, startVelocity: 0)
                        }
                        KeyframeTrack(\.flashScale) {
                            MoveKeyframe(0.15)
                            SpringKeyframe(1.0, duration: 0.5, spring: .bouncy)
                            CubicKeyframe(1.4, duration: 0.7)
                        }
                        KeyframeTrack(\.ring) {
                            MoveKeyframe(0)
                            CubicKeyframe(1, duration: 0.9)
                        }
                    }
                    .blendMode(.plusLighter)
                    .allowsHitTesting(false)
            }
    }

    fileprivate struct Burst {
        var flash: Double = 0
        var flashScale: CGFloat = 0.15
        var ring: CGFloat = 0
    }
}

/// The flash and ring at one moment of the burst.
private struct BurstView: View {
    let burst: WormholeEffect.Burst
    let origin: CGPoint
    let radius: CGFloat
    let reduceMotion: Bool

    var body: some View {
        let blue = Color(red: 0.25, green: 0.55, blue: 1)
        ZStack {
            // A circle, not the gradient's own square: its corners showed as a tinted square under plusLighter.
            Circle()
                .fill(RadialGradient(colors: [Color(red: 0.85, green: 0.95, blue: 1), blue, .clear],
                                     center: .center, startRadius: 0, endRadius: radius))
                .frame(width: radius * 2, height: radius * 2)
                .scaleEffect(reduceMotion ? 1 : burst.flashScale)
                .opacity(burst.flash)
            if !reduceMotion, burst.ring > 0, burst.ring < 1 {
                Circle()
                    .strokeBorder(blue, lineWidth: radius * 0.08 * (1 - burst.ring))
                    .blur(radius: radius * 0.03)
                    .frame(width: radius * 4 * burst.ring, height: radius * 4 * burst.ring)
                    .opacity(0.9 * (1 - burst.ring))
            }
        }
        .position(origin)
    }
}

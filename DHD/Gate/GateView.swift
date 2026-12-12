import SwiftUI

/// The Stargate, from the Blender renders (scripts/render_gate.sh), back to front:
/// - the event horizon (open) or the iris (closed), inside the lip;
/// - the glyph ring, turned to `ringAngle` (animated unless Reduce Motion is on);
/// - the outer ring with its chevrons, unlit;
/// - the lit chevrons, clipped to the locked ones and to the top chevron while it engages;
/// - while the pool is open, its light on the stone around it;
/// - the kawoosh, which bursts out over the ring as a wormhole forms.
///
/// Behind it all, an open pool casts a soft blue glow on the room.
///
/// As a wormhole forms, a blue-white flash blooms over the gate and the gate jolts; the pool appears under the
/// kawoosh and is revealed as the plume is drawn back. When it shuts down, the pool collapses into its centre with a
/// flash.
///
/// Chevrons light in the show's order: 1–3 down the right, 4–6 up the left, 7 on top.
struct GateView: View {
    let lockedChevrons: Int
    /// Degrees clockwise the glyph ring has turned (cumulative).
    let ringAngle: Double
    /// The top chevron is engaging on the glyph under it.
    let isEngaging: Bool
    let isOpen: Bool
    let isIrisClosed: Bool
    /// Bumped when a wormhole forms (the kawoosh) and when one shuts down.
    let kawooshes: Int
    let shutdowns: Int
    /// Off for snapshots: `ImageRenderer` can't draw the kawoosh's video player and puts a placeholder in its place.
    var showsKawoosh = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The kawoosh playing, if any: `kawooshes` when it began.
    @State private var kawoosh: Int?

    /// The top chevron, which engages on every glyph.
    private static let topChevron = 7

    var body: some View {
        GeometryReader { geometry in
            let size = min(geometry.size.width, geometry.size.height)
            let unit = size / GateArtwork.size
            let lip = GateArtwork.innerRadius * unit * 2
            let isPoolShowing = isOpen && !isIrisClosed
            ZStack {
                ZStack {
                    if isOpen {
                        EventHorizonView()
                            .transition(AsymmetricTransition(insertion: OpacityTransition(), removal: Collapse()))
                    }
                    // The blades spiral shut slowly and snap open (see `Iris`).
                    IrisView(isClosed: isIrisClosed)
                }
                .frame(width: lip, height: lip)
                .clipShape(Circle())

                layer("GateGlyphRing")
                    .rotationEffect(.degrees(ringAngle))
                    .animation(reduceMotion ? nil : .easeInOut(duration: Self.spinSeconds), value: ringAngle)
                layer("GateBase")
                layer("GateChevronsLit")
                    .mask { litChevrons(unit: unit) }
                    .animation(.easeOut(duration: 0.12), value: litNumbers)
                if isPoolShowing {
                    GateLightView(lip: GateArtwork.innerRadius * 2 / GateArtwork.size)
                        .mask {
                            ZStack {
                                layer("GateGlyphRing")
                                layer("GateBase")
                            }
                        }
                        .transition(.opacity)
                }
            }
            .frame(width: size, height: size)
            // Overlays and backgrounds can be larger than the gate without resizing it: inside the stack above, a
            // view larger than the gate grows the stack, and every artwork layer with it, off the chevron outlines.
            .overlay {
                if showsKawoosh && !reduceMotion {
                    // Always there, so its player is ready the moment a wormhole forms.
                    KawooshView(playing: kawoosh)
                        .frame(width: lip * Kawoosh.reach, height: lip * Kawoosh.reach)
                        .allowsHitTesting(false)
                }
            }
            .background {
                if isPoolShowing {
                    Circle()
                        .fill(RadialGradient(colors: [Color(red: 0.2, green: 0.5, blue: 1).opacity(0.3), .clear],
                                             center: .center, startRadius: lip * 0.45, endRadius: size * 0.72))
                        .frame(width: size * 1.5, height: size * 1.5)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }
            }
            .keyframeAnimator(initialValue: 0.0, trigger: shutdowns) { content, flash in
                content.overlay {
                    Circle()
                        .fill(Color(red: 0.6, green: 0.85, blue: 1))
                        .frame(width: lip, height: lip)
                        .scaleEffect(max(flash, 0.01))
                        // Drawn over everything, iris included: a closed iris lets no light through.
                        .opacity(isIrisClosed ? 0 : flash)
                        .blendMode(.plusLighter)
                }
            } keyframes: { _ in
                MoveKeyframe(0)
                LinearKeyframe(0.8, duration: 0.06)
                // From rest: a cubic keyframe otherwise inherits the ramp's speed and overshoots far past it.
                CubicKeyframe(0, duration: 0.6, startVelocity: 0)
            }
            .modifier(WormholeEffect(origin: CGPoint(x: size / 2, y: size / 2), radius: lip * 0.7,
                                     trigger: kawooshes))
            .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
        }
        .aspectRatio(1, contentMode: .fit)
        .onChange(of: kawooshes) { kawoosh = kawooshes }
        .task(id: kawoosh) {
            guard kawoosh != nil else { return }
            try? await Task.sleep(for: .seconds(Kawoosh.duration))
            kawoosh = nil
        }
        .animation(.easeInOut(duration: 0.4), value: isOpen)
        // The pool's light follows the blades (Reduce Motion fades the iris in and out instead).
        .animation(reduceMotion ? .easeInOut(duration: 0.5) : Iris.lightAnimation(closing: isIrisClosed),
                   value: isIrisClosed)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Stargate")
        .accessibilityValue(accessibilityValue)
    }

    private static var spinSeconds: Double {
        let spin = WormholeConfig.chevronSpin.components
        return Double(spin.seconds) + Double(spin.attoseconds) / 1e18
    }

    private func layer(_ name: String) -> some View {
        Image(name)
            .resizable()
            .interpolation(.high)
            .accessibilityHidden(true)
    }

    /// The chevrons showing lit: the locked ones, and the top one while it engages.
    private var litNumbers: Set<Int> {
        var numbers: Set<Int> = lockedChevrons > 0 ? Set(1...min(lockedChevrons, GateArtwork.chevrons.count)) : []
        if isEngaging { numbers.insert(Self.topChevron) }
        return numbers
    }

    private func litChevrons(unit: CGFloat) -> some View {
        let lit = litNumbers
        return Path { path in
            for chevron in GateArtwork.chevrons where lit.contains(chevron.number) {
                path.addPath(chevron.outline, transform: CGAffineTransform(scaleX: unit, y: unit))
            }
        }
        .fill(.white)
    }

    private var accessibilityValue: String {
        if isIrisClosed { return "Iris closed" }
        if isOpen { return "Wormhole open" }
        return lockedChevrons == 0 ? "Idle" : "\(lockedChevrons) chevrons locked"
    }
}

/// The pool collapsing into its centre as the wormhole shuts down. A shrinking mask, not a scale: a scaled shader view
/// is shaded in the wrong coordinates while it animates.
private struct Collapse: Transition {
    func body(content: Content, phase: TransitionPhase) -> some View {
        content
            .mask { Circle().scaleEffect(phase.isIdentity ? 1 : 0.02) }
            .opacity(phase.isIdentity ? 1 : 0)
    }
}

#Preview {
    VStack {
        GateView(lockedChevrons: 7, ringAngle: 0, isEngaging: false, isOpen: true, isIrisClosed: false, kawooshes: 0,
                 shutdowns: 0)
        GateView(lockedChevrons: 3, ringAngle: 40, isEngaging: true, isOpen: false, isIrisClosed: false,
                 kawooshes: 0, shutdowns: 0)
    }
    .padding()
    .background(.black)
}

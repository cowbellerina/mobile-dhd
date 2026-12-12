import SwiftUI

/// A 44 pt round glass button with one symbol: the corner buttons of the DHD and gate screens.
struct RoundGlassButton: View {
    let systemImage: String
    let label: String
    let identifier: String
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassCircle()
        .opacity(isEnabled ? 1 : 0.4)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }
}

/// Clears the dialed address.
struct AbortButton: View {
    let action: () -> Void
    var identifier = "abort-button"

    var body: some View {
        RoundGlassButton(systemImage: "xmark", label: "Abort", identifier: identifier, action: action)
    }
}

/// A dark glass capsule for secondary controls (the iris, mute), matching the round corner buttons. `isOn` tints the
/// label amber, for a control that's switched on.
struct GlassPillButtonStyle: ButtonStyle {
    var isOn = false

    func makeBody(configuration: Configuration) -> some View {
        GlassPill(label: configuration.label, isOn: isOn, isPressed: configuration.isPressed)
    }

    private struct GlassPill: View {
        let label: Configuration.Label
        let isOn: Bool
        let isPressed: Bool
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            label
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isOn ? AnyShapeStyle(Theme.Colors.chevronAmber) : AnyShapeStyle(.primary))
                .padding(.horizontal, Theme.Spacing.md)
                .frame(minHeight: 44)
                .contentShape(Capsule())
                .glassCapsule()
                .opacity(isEnabled ? (isPressed ? 0.7 : 1) : 0.4)
        }
    }
}

extension View {
    /// The round glass look of the DHD's corner buttons: glass on iOS 26+, material before.
    @ViewBuilder
    func glassCircle() -> some View {
        if #available(iOS 26, *) {
            glassEffect(.regular.interactive(), in: .circle)
        } else {
            background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().strokeBorder(.white.opacity(0.12), lineWidth: 0.5))
        }
    }
}

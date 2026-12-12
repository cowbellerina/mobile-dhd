import SwiftUI

/// Picks the gate's address on the DHD, where the glyphs already are: a banner says what's going on, the chevrons
/// show the address so far, ✕ clears it, and the dome saves it. Presented full screen from the gate.
@MainActor
struct GateAddressPicker: View {
    let model: GateAddressPickerModel
    /// Called after the dome saves, and on Cancel.
    let onDone: () -> Void
    @State private var tilt = DeviceTilt()

    var body: some View {
        VStack(spacing: 0) {
            banner

            HStack(spacing: Theme.Spacing.sm) {
                ChevronDisplayView(sequence: model.sequence)
                AbortButton(action: model.clear, identifier: "gate-address-clear")
            }
            .padding(.top, Theme.Spacing.sm)

            DialHomeDeviceView(
                dialedSlugs: model.sequence,
                isDomeActive: model.isComplete,
                tilt: tilt,
                onGlyphTap: model.glyphTapped,
                onDomeTap: { if model.save() { onDone() } }
            )
            .padding(.horizontal, Theme.Spacing.sm)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background { StageBackground(tilt: tilt).ignoresSafeArea() }
        .trackingTilt(tilt)
        .sensoryFeedback(trigger: model.sequence.count) { old, new in
            guard new > old else { return nil }
            return new == DialingConfig.maxSequenceLength
                ? .impact(weight: .heavy, intensity: 1)
                : .impact(flexibility: .rigid, intensity: 0.8)
        }
        .sensoryFeedback(.success, trigger: model.saves)
    }

    /// Marks this DHD as setting the gate's address, not dialing, and says how to finish.
    private var banner: some View {
        HStack(spacing: Theme.Spacing.sm) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Setting gate address")
                    .font(.subheadline.weight(.semibold))
                    .accessibilityIdentifier("gate-address-picker")
                Text(model.isComplete ? "Press the dome to save." : "Dial seven glyphs, then press the dome.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: Theme.Spacing.sm)
            Button("Cancel", action: onDone)
                .font(.subheadline.weight(.semibold))
                .tint(Theme.Colors.chevronAmber)
                .accessibilityIdentifier("gate-address-cancel")
        }
        .padding(.horizontal, Theme.Spacing.md)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.12), lineWidth: 0.5))
        .padding(.horizontal, Theme.Spacing.md)
        .padding(.top, Theme.Spacing.sm)
    }
}

#Preview {
    GateAddressPicker(model: GateAddressPickerModel(feedback: LiveDHDFeedback()) { _ in }, onDone: {})
}

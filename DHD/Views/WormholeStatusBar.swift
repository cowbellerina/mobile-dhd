import SwiftUI

/// Shown on the DHD while a wormhole to a nearby gate is open: who it's open to, the gate's iris, mute and End.
struct WormholeStatusBar: View {
    let gateName: String?
    let isIrisClosed: Bool
    let canBeHeard: Bool
    @Binding var isMuted: Bool
    let onEnd: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            HStack(spacing: Theme.Spacing.sm) {
                Circle()
                    .fill(isIrisClosed ? Color(white: 0.5) : Color(red: 0.35, green: 0.7, blue: 1))
                    .frame(width: 10, height: 10)
                    .shadow(color: isIrisClosed ? .clear : .cyan, radius: 4)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .accessibilityIdentifier("wormhole-status")
                Spacer(minLength: Theme.Spacing.sm)
                Toggle(isOn: $isMuted) {
                    Image(systemName: isMuted ? "mic.slash.fill" : "mic.fill")
                        .accessibilityLabel(isMuted ? "Unmute" : "Mute")
                }
                .toggleStyle(.button)
                .tint(Theme.Colors.chevronAmber)
                .disabled(!canBeHeard)
                .accessibilityIdentifier("dhd-mute")
                Button(action: onEnd) {
                    Image(systemName: "phone.down.fill")
                        .accessibilityLabel("End Wormhole")
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .accessibilityIdentifier("dhd-end-wormhole")
            }
            if !canBeHeard {
                SettingsHint(message: "Microphone access is off, so the other side can't hear you.",
                             alignment: .leading, identifier: "dhd-mic-hint")
            }
        }
        .padding(.horizontal, Theme.Spacing.md)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.12), lineWidth: 0.5))
        .padding(.horizontal, Theme.Spacing.md)
        .padding(.top, Theme.Spacing.sm)
        .accessibilityElement(children: .contain)
    }

    private var title: String {
        if isIrisClosed { return "Iris closed" }
        guard let gateName, !gateName.isEmpty else { return "Wormhole open" }
        return "Wormhole open · \(gateName)"
    }
}

/// Shown on the DHD while it looks for a nearby gate with the dialed address, before a wormhole opens or the dial
/// falls back to the phone Cartouche.
struct DialingBanner: View {
    var body: some View {
        HStack(spacing: Theme.Spacing.sm) {
            ProgressView()
                .tint(.secondary)
            Text("Dialing…")
                .font(.subheadline.weight(.semibold))
        }
        .padding(.horizontal, Theme.Spacing.md)
        .padding(.vertical, 12)
        .glassCapsule()
        .padding(.top, Theme.Spacing.sm)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("dialing-banner")
        .onAppear {
            AccessibilityNotification.Announcement("Dialing").post()
        }
    }
}

#Preview {
    VStack {
        WormholeStatusBar(gateName: "Abydos", isIrisClosed: false, canBeHeard: true, isMuted: .constant(false),
                          onEnd: {})
        WormholeStatusBar(gateName: nil, isIrisClosed: true, canBeHeard: false, isMuted: .constant(false),
                          onEnd: {})
        DialingBanner()
    }
    .frame(maxHeight: .infinity)
    .background(.black)
}

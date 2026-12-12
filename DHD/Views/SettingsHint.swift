import SwiftUI
import UIKit

/// Why something doesn't work (a permission is off), with a button to the app's page in Settings.
struct SettingsHint: View {
    let message: String
    var alignment = HorizontalAlignment.center
    /// Set on the message, so UI tests can find the hint.
    var identifier: String?
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: alignment, spacing: Theme.Spacing.xs) {
            Text(message)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(alignment == .leading ? .leading : .center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier(identifier ?? "")
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            .font(.footnote.weight(.semibold))
            .tint(Theme.Colors.chevronAmber)
            .accessibilityIdentifier(identifier.map { "\($0)-settings" } ?? "")
        }
        .frame(maxWidth: .infinity, alignment: Alignment(horizontal: alignment, vertical: .center))
    }
}

#Preview {
    SettingsHint(message: "Microphone access is off, so the other side can't hear you.")
        .padding()
        .background(.black)
}

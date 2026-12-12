import SwiftUI

/// Offered after a wormhole to a gate that isn't in the Local Cartouche closes: name the address to dial it again.
struct SaveGateSheet: View {
    let sequence: DialingSequence
    let onSave: (String) -> Void
    let onDiscard: () -> Void
    @State private var name: String

    init(sequence: DialingSequence, suggestedName: String, onSave: @escaping (String) -> Void,
         onDiscard: @escaping () -> Void) {
        self.sequence = sequence
        self.onSave = onSave
        self.onDiscard = onDiscard
        _name = State(initialValue: suggestedName)
    }

    var body: some View {
        VStack(spacing: Theme.Spacing.md) {
            VStack(spacing: Theme.Spacing.xs) {
                Text(DHDViewModel.Alert.saveGate(suggestedName: "").title)
                    .font(.title2.bold())
                Text(DHDViewModel.Alert.saveGate(suggestedName: "").message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            ChevronDisplayView(sequence: sequence, tileSize: 36, verticalPadding: Theme.Spacing.xs)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Address")
                .accessibilityValue(sequence.compactMap { Glyph.named($0)?.name }.joined(separator: ", "))

            TextField("Gate name", text: $name)
                .textFieldStyle(.roundedBorder)
                .textInputAutocapitalization(.words)
                .submitLabel(.done)
                .accessibilityIdentifier("save-gate-name")

            VStack(spacing: Theme.Spacing.sm) {
                Button {
                    onSave(name)
                } label: {
                    Label("Save to Cartouche", systemImage: "bookmark.fill")
                        .frame(maxWidth: .infinity)
                }
                .prominentButtonStyle()
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityIdentifier("save-gate-button")

                Button("Discard", role: .destructive, action: onDiscard)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityIdentifier("discard-gate-button")
            }
            .controlSize(.large)
        }
        .padding(.horizontal, Theme.Spacing.lg)
        .padding(.top, Theme.Spacing.xl)
        .padding(.bottom, Theme.Spacing.sm)
        .fittedSheet()
        .presentationDragIndicator(.visible)
    }
}

#Preview {
    Color.black.sheet(isPresented: .constant(true)) {
        SaveGateSheet(sequence: ["earth", "taurus", "leo", "virgo", "scorpio", "aries", "orion"],
                      suggestedName: "Abydos", onSave: { _ in }, onDiscard: {})
    }
}

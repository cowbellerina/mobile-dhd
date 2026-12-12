import SwiftUI

/// Stargate mode: this phone as a gate. Its address is in the top row like the DHD's chevrons (mode switch before it,
/// Edit after it). While the gate waits, its name and what it's doing sit inside the ring; once a dial arrives they
/// give way to the gate itself. The iris (and mute while a wormhole is open) is right below the gate. The gate
/// advertises only while this screen is showing.
@MainActor
struct GateScreen: View {
    let model: GateViewModel
    /// Asks to switch the phone to the DHD.
    let onSwitchMode: () -> Void
    /// The open address picker, if any.
    @State private var picker: GateAddressPickerModel?
    @State private var isNaming = false
    @State private var nameDraft = ""
    @State private var showsHelp = false

    var body: some View {
        VStack(spacing: 0) {
            addressRow

            // The gate takes all the room the rest leaves, as the DHD does, up to the full width on an iPad. Only
            // when the rest doesn't fit beside a usable gate (a small phone at a large text size) does it scroll.
            ViewThatFits(in: .vertical) {
                content(gateFills: true)
                ScrollView {
                    content(gateFills: false)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .background { StageBackground().ignoresSafeArea() }
        .overlay { GateWarmUp() } // the first wormhole and iris as smooth as the rest
        .task { await model.appear() }
        .onDisappear { model.disappear() }
        .alert("Gate Name", isPresented: $isNaming) {
            TextField("Name", text: $nameDraft)
                .textInputAutocapitalization(.words)
                .accessibilityIdentifier("gate-name-field")
            Button("Save") { model.setName(nameDraft) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Shown on the DHD that dials this gate.")
        }
        .fullScreenCover(item: $picker, onDismiss: model.endAddressEdit) { picker in
            GateAddressPicker(model: picker) { self.picker = nil }
        }
        .sensoryFeedback(trigger: model.lockedChevrons) { old, new in
            guard new > old else { return nil }
            return new == DialingConfig.maxSequenceLength
                ? .impact(weight: .heavy, intensity: 1)
                : .impact(flexibility: .rigid, intensity: 0.8)
        }
        .sensoryFeedback(.success, trigger: model.kawooshes)
        .sensoryFeedback(.impact(weight: .heavy), trigger: model.shutdowns)
    }

    /// The gate and its controls. With `gateFills`, the gate grows to fill the height the rest leaves; otherwise it's
    /// as wide as the screen and the whole scrolls.
    private func content(gateFills: Bool) -> some View {
        VStack(spacing: Theme.Spacing.md) {
            GateView(lockedChevrons: model.lockedChevrons, ringAngle: model.ringAngle,
                     isEngaging: model.isEngaging, isOpen: model.phase == .open,
                     isIrisClosed: model.isIrisClosed, kawooshes: model.kawooshes,
                     shutdowns: model.shutdowns)
                .overlay { insideRing }
                .animation(.easeInOut(duration: 0.3), value: model.phase == .idle)
                .frame(minHeight: gateFills ? Self.minimumGateSide : nil,
                       maxHeight: gateFills ? .infinity : nil)
                // About the margin the DHD's artwork leaves at its sides.
                .padding(.horizontal, Theme.Spacing.lg)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: Theme.Spacing.sm) { controls }
                VStack(spacing: Theme.Spacing.sm) { controls }
            }
            .padding(.horizontal, Theme.Spacing.md)

            if model.localNetworkDenied {
                SettingsHint(message: "Local Network access is off, so DHDs nearby can't find this gate.",
                             identifier: "gate-network-hint")
                    .padding(.horizontal, Theme.Spacing.lg)
            }

            if !model.microphoneAllowed {
                SettingsHint(message: "Microphone access is off, so the other side can't hear you.",
                             identifier: "gate-mic-hint")
                    .padding(.horizontal, Theme.Spacing.lg)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, Theme.Spacing.md)
    }

    /// Below this the gate is too small to follow, so the screen scrolls instead.
    private static let minimumGateSide: CGFloat = 260

    /// The gate's address where the DHD shows its chevrons: the mode switch before it, Edit after it. The address
    /// is lit, so it's easy to read out.
    private var addressRow: some View {
        HStack(spacing: Theme.Spacing.sm) {
            ModeSwitchButton(target: .dhd, action: onSwitchMode)
            // The chevrons shrink to leave room for the corner buttons on narrow phones, as on the DHD.
            ViewThatFits(in: .horizontal) {
                ChevronDisplayView(sequence: model.settings.address, tileSize: 38)
                ChevronDisplayView(sequence: model.settings.address, tileSize: 34)
                ChevronDisplayView(sequence: model.settings.address, tileSize: 30)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Gate address")
            .accessibilityValue(glyphNames.joined(separator: ", "))
            .accessibilityIdentifier("gate-address")
            // The address can only change while nothing is arriving.
            RoundGlassButton(systemImage: "pencil", label: "Edit Address", identifier: "gate-edit-address") {
                picker = model.beginAddressEdit()
            }
            .disabled(model.phase != .idle)
        }
        .padding(.horizontal, Theme.Spacing.sm)
        .padding(.top, Theme.Spacing.sm)
    }

    /// The name and what the gate is doing, inside the ring while it waits. Once a dial arrives they make way: the
    /// gate shows what's happening.
    private var insideRing: some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            if model.phase == .idle {
                VStack(spacing: Theme.Spacing.sm) {
                    nameButton
                    status
                }
                .frame(maxWidth: side * GateArtwork.innerRadius * 2 / GateArtwork.size * 0.82)
                .shadow(color: .black.opacity(0.6), radius: 6) // legible over the closed iris
                .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
                .transition(.opacity)
            }
        }
    }

    /// What the gate is doing, with how to use it behind the info button.
    private var status: some View {
        HStack(spacing: Theme.Spacing.xs) {
            Text(statusText)
                .font(.headline)
                .minimumScaleFactor(0.7)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("gate-status")
            Button {
                showsHelp = true
            } label: {
                Image(systemName: "info.circle")
                    .font(.headline)
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("How the Stargate Works")
            .accessibilityIdentifier("gate-help")
            .popover(isPresented: $showsHelp) {
                Text("Dial this address on the DHD of another phone nearby to open a wormhole. Close the iris to "
                     + "turn dials away.")
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(width: 260)
                    .padding()
                    .accessibilityIdentifier("gate-help-text")
                    .presentationCompactAdaptation(.popover)
            }
        }
        // Centres the status text, not the text plus the button.
        .padding(.leading, 44 + Theme.Spacing.xs)
    }

    /// The gate's name, with a pencil after it to rename it.
    private var nameButton: some View {
        Button {
            nameDraft = model.settings.name
            isNaming = true
        } label: {
            HStack(spacing: 6) {
                Text(model.settings.name.isEmpty ? "Add a name" : model.settings.name)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                Image(systemName: "pencil")
                    .foregroundStyle(.secondary)
            }
            .font(.title3.weight(.semibold))
        }
        .tint(model.settings.name.isEmpty ? Theme.Colors.chevronAmber : .primary)
        .disabled(model.phase != .idle)
        .accessibilityLabel(model.settings.name.isEmpty ? "Add a name" : model.settings.name)
        .accessibilityHint("Renames the gate")
        .accessibilityIdentifier("gate-name-button")
    }

    @ViewBuilder
    private var controls: some View {
        Button {
            model.toggleIris()
        } label: {
            Label(model.isIrisClosed ? "Open Iris" : "Close Iris",
                  systemImage: model.isIrisClosed ? "circle.circle" : "circle.circle.fill")
        }
        .buttonStyle(GlassPillButtonStyle(isOn: model.isIrisClosed))
        .accessibilityIdentifier("gate-iris-toggle")

        if model.phase == .open {
            Button {
                model.isMuted.toggle()
            } label: {
                Label("Mute", systemImage: model.isMuted ? "mic.slash.fill" : "mic.fill")
            }
            .buttonStyle(GlassPillButtonStyle(isOn: model.isMuted))
            .disabled(!model.canBeHeard)
            .accessibilityAddTraits(model.isMuted ? .isSelected : [])
            .accessibilityIdentifier("gate-mute")
        }
    }

    private var glyphNames: [String] {
        model.settings.address.compactMap { Glyph.named($0)?.name }
    }

    /// Shown only while the gate waits.
    private var statusText: String {
        model.isIrisClosed ? "Iris closed" : "Waiting for a dial"
    }
}

#Preview {
    GateScreen(model: .live(), onSwitchMode: {})
}

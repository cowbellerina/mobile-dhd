import SwiftUI

/// The DHD tab: the mode switch, chevron display, abort button, and the DHD itself, on a dim stage lit from the upper
/// left.
@MainActor
struct DHDScreen: View {
    let model: DHDViewModel
    /// Asks to switch the phone to the Stargate.
    let onSwitchMode: () -> Void
    @State private var tilt = DeviceTilt()
    /// Save was tapped on the unknown-address sheet: the contact picker opens once the sheet has gone, since a
    /// picker presented while the sheet is still on screen is torn down with it.
    @State private var savesAfterSheet = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Theme.Spacing.sm) {
                ModeSwitchButton(target: .stargate, action: onSwitchMode)
                // The chevrons shrink to leave room for the corner buttons on narrow phones.
                ViewThatFits(in: .horizontal) {
                    ChevronDisplayView(sequence: model.sequence, tileSize: 38)
                    ChevronDisplayView(sequence: model.sequence, tileSize: 34)
                    ChevronDisplayView(sequence: model.sequence, tileSize: 30)
                }
                // Inactive while a wormhole is open: the dome shuts it down instead.
                AbortButton(action: model.reset)
                    .opacity(model.wormhole == nil ? 1 : 0)
                    .disabled(model.wormhole != nil)
            }
            .padding(.horizontal, Theme.Spacing.sm)
            .padding(.top, Theme.Spacing.sm)

            DialHomeDeviceView(
                dialedSlugs: model.sequence,
                isDomeActive: model.isDomeActive,
                isEngaged: model.isEngaged,
                tilt: tilt,
                onGlyphTap: model.glyphTapped,
                onDomeTap: { Task { await model.domeTapped() } }
            )
            .padding(.horizontal, Theme.Spacing.sm)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // The wormhole status, the dialing banner and the saved banner sit in the open space above the DHD, clear
            // of the chevrons and the abort button.
            .overlay(alignment: .top) {
                if let wormhole = model.wormhole {
                    WormholeStatusBar(gateName: wormhole.gateName, isIrisClosed: wormhole.isIrisClosed,
                                      canBeHeard: wormhole.canBeHeard,
                                      isMuted: Binding(get: { model.isMuted }, set: { model.isMuted = $0 }),
                                      onEnd: model.endWormhole)
                        .transition(.offset(y: -12).combined(with: .opacity))
                } else if model.isDialingGate {
                    DialingBanner()
                        .transition(.offset(y: -12).combined(with: .opacity))
                } else if case .saved = model.alert, let alert = model.alert {
                    SavedBanner(message: alert.message)
                        .transition(.offset(y: -12).combined(with: .opacity))
                }
            }
            .animation(.spring(duration: 0.35), value: model.wormhole == nil)
            .animation(.spring(duration: 0.35), value: model.isDialingGate)
        }
        .background { StageBackground(tilt: tilt).ignoresSafeArea() }
        .trackingTilt(tilt)
        .sensoryFeedback(trigger: model.sequence.count) { old, new in
            guard new > old else { return nil }
            // The seventh chevron locks harder: the address is complete.
            return new == DialingConfig.maxSequenceLength
                ? .impact(weight: .heavy, intensity: 1)
                : .impact(flexibility: .rigid, intensity: 0.8)
        }
        .sensoryFeedback(.success, trigger: model.wormholes)
        .sensoryFeedback(.error, trigger: model.failedDials)
        .sensoryFeedback(.impact(weight: .heavy), trigger: model.shutdowns)
        .sheet(isPresented: isPresented(.saveGate(suggestedName: ""))) {
            if case .saveGate(let suggestedName) = model.alert, let address = model.pendingSaveAddress {
                SaveGateSheet(sequence: address, suggestedName: suggestedName,
                              onSave: { model.saveGate(name: $0) },
                              onDiscard: { model.discardGateSave() })
            }
        }
        .sheet(isPresented: isPresented(.unknownAddress), onDismiss: {
            guard savesAfterSheet else { return }
            savesAfterSheet = false
            Task { await model.saveAddress() }
        }) {
            UnknownAddressSheet(
                sequence: model.sequence,
                gatesUnreachable: model.gatesUnreachable,
                onSave: {
                    savesAfterSheet = true
                    model.alert = nil
                },
                onDiscard: {
                    model.alert = nil
                    model.reset()
                }
            )
        }
        .animation(.spring(duration: 0.35), value: model.alert)
        .task(id: model.alert) {
            // The saved banner confirms and gets out of the way.
            guard case .saved = model.alert else { return }
            try? await Task.sleep(for: Theme.Timing.savedBannerDuration)
            if case .saved = model.alert { model.alert = nil }
        }
        .alert(model.alert?.title ?? "", isPresented: isSystemAlertPresented, presenting: model.alert) { _ in
            Button("OK") {}
        } message: { alert in
            Text(alert.message)
        }
    }

    /// Errors and failed gate dials show as a system alert; setting false clears them.
    private var isSystemAlertPresented: Binding<Bool> {
        let kinds: [DHDViewModel.Alert.Kind] = [.error, .gateBusy, .irisClosed]
        return Binding(
            get: { model.alert.map { kinds.contains($0.kind) } ?? false },
            set: { if !$0, let kind = model.alert?.kind, kinds.contains(kind) { model.alert = nil } }
        )
    }

    /// Whether `model.alert` is of the same kind as `kind` (ignoring associated values); setting false clears it.
    private func isPresented(_ kind: DHDViewModel.Alert) -> Binding<Bool> {
        Binding(
            get: { model.alert?.kind == kind.kind },
            set: { if !$0, model.alert?.kind == kind.kind { model.alert = nil } }
        )
    }
}

#Preview {
    DHDScreen(model: .live(), onSwitchMode: {})
}

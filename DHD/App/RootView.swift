import SwiftUI

/// The phone is either a DHD, with the DHD and Cartouche (saved addresses) tabs, or a Stargate, the gate screen on
/// its own. The mode is kept across launches; a corner button on the DHD and gate screens switches it.
///
/// A wormhole collapses when its side leaves its screen (another tab or mode) or the app goes to the background.
@MainActor
struct RootView: View {
    enum Tab {
        case dhd, cartouche
    }

    let dhdModel: DHDViewModel
    let gateModel: GateViewModel
    @AppStorage(AppMode.storageKey) private var mode = AppMode.dhd
    @State private var tab = Tab.dhd
    @State private var redials = 0
    /// A switch waiting for confirmation, because it would end a wormhole or a dial arriving at the gate.
    @State private var pendingMode: AppMode?
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            switch mode {
            case .dhd:
                TabView(selection: $tab) {
                    DHDScreen(model: dhdModel, onSwitchMode: { requestSwitch(to: .stargate) })
                        .tabItem { Label("DHD", systemImage: "circle.circle.fill") }
                        .tag(Tab.dhd)

                    CartoucheScreen(onRedial: redial)
                        .tabItem { Label("Cartouche", systemImage: "bookmark.fill") }
                        .tag(Tab.cartouche)
                }
                .onChange(of: tab) { old, _ in
                    if old == .dhd { dhdModel.collapseWormhole() }
                }
            case .stargate:
                GateScreen(model: gateModel, onSwitchMode: { requestSwitch(to: .dhd) })
            }
        }
        .onChange(of: mode) { old, _ in
            // The gate stops on its own as its screen goes away.
            if old == .dhd { dhdModel.collapseWormhole() }
        }
        .confirmationDialog(confirmationTitle, isPresented: isConfirmingSwitch, titleVisibility: .visible,
                            presenting: pendingMode) { target in
            Button("End Wormhole and Switch", role: .destructive) { mode = target }
                .accessibilityIdentifier("confirm-mode-switch")
        }
        // Auto-lock would send the app to the background, collapsing the wormhole or stopping the gate.
        .onChange(of: keepsScreenAwake, initial: true) { _, awake in
            UIApplication.shared.isIdleTimerDisabled = awake
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                dhdModel.collapseWormhole()
                gateModel.disappear()
            case .active where mode == .stargate:
                Task { await gateModel.appear() }
            default:
                break
            }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: redials)
        // The catalog's AccentColor is the app's global accent too, but the tab bar only follows an explicit tint.
        .tint(Theme.Colors.chevronAmber)
    }

    private var keepsScreenAwake: Bool {
        ScreenAwake.shouldStayAwake(inStargateMode: mode == .stargate, wormholeOpen: dhdModel.wormhole != nil,
                                    dialing: dhdModel.isEngaged)
    }

    /// Switches at once, unless that would end an open wormhole or a dial arriving at the gate: then asks first.
    private func requestSwitch(to target: AppMode) {
        let wouldEndSomething = switch mode {
        case .dhd: dhdModel.wormhole != nil
        case .stargate: gateModel.phase != .idle
        }
        if wouldEndSomething {
            pendingMode = target
        } else {
            mode = target
        }
    }

    private var isConfirmingSwitch: Binding<Bool> {
        Binding(get: { pendingMode != nil }, set: { if !$0 { pendingMode = nil } })
    }

    private var confirmationTitle: String {
        pendingMode == .stargate ? "End the wormhole and switch to Stargate?" : "End the wormhole and switch to DHD?"
    }

    private func redial(_ sequence: DialingSequence) {
        redials += 1
        tab = .dhd
        dhdModel.startAutoDial(sequence)
    }
}

#Preview {
    RootView(dhdModel: .live(), gateModel: .live())
}

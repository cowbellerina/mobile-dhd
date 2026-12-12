import SwiftUI

/// The corner button that switches the phone between the DHD and the Stargate. Quiet on purpose: people switch
/// rarely. The symbol is a placeholder until the artwork pass.
struct ModeSwitchButton: View {
    /// The mode the button switches to.
    let target: AppMode
    let action: () -> Void

    var body: some View {
        RoundGlassButton(systemImage: "arrow.triangle.2.circlepath",
                         label: target == .stargate ? "Switch to Stargate" : "Switch to DHD",
                         identifier: "mode-switch", action: action)
    }
}

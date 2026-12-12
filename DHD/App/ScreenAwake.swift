/// When the screen must not auto-lock: a locked phone goes to the background, which collapses wormholes and stops
/// the gate.
enum ScreenAwake {
    static func shouldStayAwake(inStargateMode: Bool, wormholeOpen: Bool, dialing: Bool) -> Bool {
        inStargateMode || wormholeOpen || dialing
    }
}

/// Sound feedback for gate events. Haptics are `.sensoryFeedback` in `GateScreen`.
@MainActor
protocol GateFeedback: AnyObject {
    func chevronLocked()
    func wormholeEstablished()
    func wormholeShutdown()
    /// An incoming dial hit the closed iris.
    func dialBlocked()
    func irisClosed()
    func irisOpened()
    /// A glyph went into the gate's address in the address picker (the DHD's glyph sound).
    func glyphEncoded()
}

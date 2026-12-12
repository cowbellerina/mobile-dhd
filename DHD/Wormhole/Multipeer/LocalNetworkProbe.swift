import Foundation
import Network

/// Finds out whether Local Network access is denied. MultipeerConnectivity doesn't say: with access denied it simply
/// finds nothing. A Bonjour browser for the same service does: it waits with a "policy denied" DNS error.
@MainActor
final class LocalNetworkProbe {
    /// `kDNSServiceErr_PolicyDenied`.
    private static let policyDenied: Int32 = -65570

    private var browser: NWBrowser?

    /// Reports `true` once access turns out to be denied, and `false` once it works (for example after the user
    /// allows it in the prompt or in Settings).
    func start(onChange: @escaping @MainActor (_ denied: Bool) -> Void) {
        stop()
        let browser = NWBrowser(for: .bonjour(type: "_\(WormholeConfig.serviceType)._tcp", domain: nil), using: .tcp)
        browser.stateUpdateHandler = { state in
            let denied: Bool?
            switch state {
            case .waiting(.dns(let code)) where code == Self.policyDenied: denied = true
            case .ready: denied = false
            default: denied = nil
            }
            guard let denied else { return }
            MainActor.assumeIsolated { onChange(denied) }
        }
        browser.start(queue: .main)
        self.browser = browser
    }

    func stop() {
        browser?.cancel()
        browser = nil
    }
}

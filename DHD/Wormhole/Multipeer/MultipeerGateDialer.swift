import Foundation
import MultipeerConnectivity

/// Looks for a nearby gate advertising the dialed address and connects to it, proving the address without sending it.
@MainActor
final class MultipeerGateDialer: GateDialer {
    /// How often the dialer checks on the search and the connection.
    private static let pollInterval: Duration = .milliseconds(50)
    /// How long a request to a gate with its iris closed stays up, so its chevrons lock.
    private static let irisKnock: Duration = .seconds(1)

    /// Cancelling the calling task ends the dial: the search stops and any connection is closed.
    func dial(_ address: DialingSequence) async -> GateDialResult {
        let localPeer = MCPeerID(displayName: MultipeerNames.makeDisplayName())
        let browser = MCNearbyServiceBrowser(peer: localPeer, serviceType: WormholeConfig.serviceType)
        // Each dial has its own search state, so a dial still winding down can't touch the next one's.
        let search = GateSearch()
        let delegate = BrowserDelegate()
        delegate.owner = search
        browser.delegate = delegate
        browser.startBrowsingForPeers()
        let probe = LocalNetworkProbe()
        probe.start { search.localNetworkDenied = $0 }
        // Set once a connected link has taken the browser over (see `connect`).
        var linkKeepsBrowsing = false
        defer {
            if !linkKeepsBrowsing {
                browser.stopBrowsingForPeers()
                browser.delegate = nil
            }
            probe.stop()
            // The browser holds its delegate weakly.
            withExtendedLifetime(delegate) {}
        }

        // Search until an available gate with the address turns up, or the search times out.
        let searchDeadline = ContinuousClock.now + WormholeConfig.searchTimeout
        while ContinuousClock.now < searchDeadline, !search.browsingFailed,
              search.pick(address)?.advert.status != .available {
            guard (try? await Task.sleep(for: Self.pollInterval)) != nil else { return .notFound }
        }
        guard let gate = search.pick(address) else {
            return search.browsingFailed || search.localNetworkDenied ? .unavailable : .notFound
        }
        Log.wormhole.info("Found gate (\(gate.advert.status.rawValue, privacy: .public))")

        let proof = GateFingerprint.proof(of: address, nonce: gate.advert.nonce)
        switch gate.advert.status {
        case .busy:
            return .busy
        case .irisClosed:
            // Knock anyway so the gate's chevrons lock, as they would in the show, and report the iris once they
            // have, as the gate turns the dial away.
            let link = MultipeerLink(localPeer: localPeer)
            browser.invitePeer(gate.peer, to: link.session, withContext: proof, timeout: 5)
            try? await Task.sleep(for: Self.irisKnock)
            link.close()
            try? await Task.sleep(for: WormholeConfig.chevronLocking(glyphs: address.count) - Self.irisKnock)
            return .irisClosed
        case .available:
            var gate = gate
            for attempt in 1...WormholeConfig.connectAttempts {
                if attempt > 1 { Log.wormhole.info("Retrying the gate (attempt \(attempt, privacy: .public))") }
                let proof = GateFingerprint.proof(of: address, nonce: gate.advert.nonce)
                switch await connect(to: gate.peer, from: localPeer, proof: proof, browser: browser) {
                case .connected(let link, let gateName):
                    linkKeepsBrowsing = true
                    return .connected(link, gateName: gateName)
                case .failed:
                    return .notFound
                case .neverConnected:
                    guard (try? await Task.sleep(for: WormholeConfig.connectRetryPause)) != nil else { return .notFound }
                    // Ask again under the gate's latest advertisement: its nonce changes with its status.
                    guard let latest = search.pick(address) else { return .notFound }
                    switch latest.advert.status {
                    case .available: gate = latest
                    case .busy: return .busy
                    case .irisClosed: return .notFound
                    }
                }
            }
            return .notFound
        }
    }

    private enum ConnectAttempt {
        case connected(MultipeerLink, gateName: String?)
        /// The session never connected; a fresh attempt may get through.
        case neverConnected
        /// Dropped after connecting, no hello, or the dial was cancelled.
        case failed
    }

    private func connect(to peer: MCPeerID, from localPeer: MCPeerID, proof: Data,
                         browser: MCNearbyServiceBrowser) async -> ConnectAttempt {
        let link = MultipeerLink(localPeer: localPeer)
        var isConnected = false, failed = false, hello: String?? = nil
        link.onConnected = { isConnected = true }
        link.onEvent = { event in
            switch event {
            case .control(.hello(let name)): hello = .some(name)
            case .disconnected: failed = true
            default: break
            }
        }
        browser.invitePeer(peer, to: link.session, withContext: proof,
                           timeout: TimeInterval(WormholeConfig.connectAttemptTimeout.components.seconds))

        let connectDeadline = ContinuousClock.now + WormholeConfig.connectAttemptTimeout
        var helloDeadline: ContinuousClock.Instant?
        while hello == nil, !failed {
            let now = ContinuousClock.now
            if isConnected, helloDeadline == nil { helloDeadline = now + WormholeConfig.helloTimeout }
            if let helloDeadline, now >= helloDeadline { break }
            if helloDeadline == nil, now >= connectDeadline { break }
            guard (try? await Task.sleep(for: Self.pollInterval)) != nil else { break }
        }

        guard let gateName = hello, !failed, !Task.isCancelled else {
            Log.wormhole.info("Connecting to the gate failed (connected: \(isConnected, privacy: .public))")
            link.close()
            return isConnected || Task.isCancelled ? .failed : .neverConnected
        }
        link.onConnected = nil
        link.onEvent = nil
        // Keep browsing while the wormhole is open. Without a Bonjour browse or advertisement, iOS turns peer-to-peer
        // Wi-Fi off a few seconds later, even with this session on it, and a wormhole that isn't on a shared Wi-Fi
        // network drops.
        browser.delegate = nil
        link.keepUntilClosed { browser.stopBrowsingForPeers() }
        return .connected(link, gateName: gateName)
    }
}

/// What one dial's browser has found so far.
@MainActor
private final class GateSearch {
    private var found: [String: (peer: MCPeerID, advert: GateAdvert)] = [:]
    var browsingFailed = false
    var localNetworkDenied = false

    func pick(_ address: DialingSequence) -> (peer: MCPeerID, advert: GateAdvert)? {
        GateDialerPolicy.pick(Array(found.values), for: address)
    }

    func found(_ peer: MCPeerID, info: [String: String]?) {
        guard let advert = GateAdvert(discoveryInfo: info) else { return }
        found[peer.displayName] = (peer, advert)
    }

    func lost(_ peer: MCPeerID) {
        found[peer.displayName] = nil
    }

    func failedToBrowse(_ error: Error) {
        Log.wormhole.error("Browsing failed: \(error.localizedDescription, privacy: .public)")
        browsingFailed = true
    }
}

/// Forwards browser callbacks to the search on the main actor.
private final class BrowserDelegate: NSObject, MCNearbyServiceBrowserDelegate, @unchecked Sendable {
    /// Set once, before browsing starts.
    weak var owner: GateSearch?

    func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID,
                 withDiscoveryInfo info: [String: String]?) {
        let peer = UncheckedSendable(value: peerID)
        Task { @MainActor [weak owner] in owner?.found(peer.value, info: info) }
    }

    func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        let peer = UncheckedSendable(value: peerID)
        Task { @MainActor [weak owner] in owner?.lost(peer.value) }
    }

    func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
        let error = UncheckedSendable(value: error)
        Task { @MainActor [weak owner] in owner?.failedToBrowse(error.value) }
    }
}

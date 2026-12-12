import XCTest
@testable import DHD

final class MultipeerPolicyTests: XCTestCase {
    private let address = ["earth", "taurus", "cetus", "virgo", "leo", "lynx", "libra"]
    private let other = ["orion", "hydra", "gemini", "aries", "norma", "cra", "mic"]
    private let nonce = "0123456789abcdef"

    // MARK: - Host

    func testHostAcceptsCorrectProof() {
        let proof = GateFingerprint.proof(of: address, nonce: nonce)
        XCTAssertEqual(GateHostPolicy.decide(proof: proof, address: address, nonce: nonce, status: .available), .accept)
    }

    func testHostDeclinesWrongOrMissingProof() {
        let wrong = GateFingerprint.proof(of: other, nonce: nonce)
        let staleNonce = GateFingerprint.proof(of: address, nonce: "fedcba9876543210")
        for proof in [wrong, staleNonce, Data(), nil] {
            XCTAssertEqual(GateHostPolicy.decide(proof: proof, address: address, nonce: nonce, status: .available), .decline)
        }
        XCTAssertEqual(GateHostPolicy.decide(proof: wrong, address: address, nonce: nonce, status: .irisClosed), .decline,
                       "A wrong address never learns about the iris")
    }

    func testHostBlocksWhenIrisClosed() {
        let proof = GateFingerprint.proof(of: address, nonce: nonce)
        XCTAssertEqual(GateHostPolicy.decide(proof: proof, address: address, nonce: nonce, status: .irisClosed), .block)
    }

    func testHostDeclinesWhenBusy() {
        let proof = GateFingerprint.proof(of: address, nonce: nonce)
        XCTAssertEqual(GateHostPolicy.decide(proof: proof, address: address, nonce: nonce, status: .busy), .decline)
    }

    func testPendingRequestFromAnotherDHDMakesTheGateBusy() {
        XCTAssertEqual(GateHostPolicy.status(.available, pending: .none), .available)
        XCTAssertEqual(GateHostPolicy.status(.available, pending: .fromAnotherPeer), .busy)
        XCTAssertEqual(GateHostPolicy.status(.irisClosed, pending: .fromAnotherPeer), .busy)
    }

    func testRetryFromTheSameDHDIsDecidedAsIfNothingWerePending() {
        let proof = GateFingerprint.proof(of: address, nonce: nonce)
        XCTAssertEqual(GateHostPolicy.decide(proof: proof, address: address, nonce: nonce,
                                             status: GateHostPolicy.status(.available, pending: .fromSamePeer)),
                       .accept)
        XCTAssertEqual(GateHostPolicy.status(.irisClosed, pending: .fromSamePeer), .irisClosed)
    }

    // MARK: - Dialer

    private func advert(_ address: DialingSequence, _ status: GateStatus) -> GateAdvert {
        GateAdvert(address: address, nonce: GateFingerprint.makeNonce(), status: status)
    }

    func testPickPrefersAvailableGate() {
        let found = [(peer: "busy", advert: advert(address, .busy)),
                     (peer: "iris", advert: advert(address, .irisClosed)),
                     (peer: "free", advert: advert(address, .available))]
        XCTAssertEqual(GateDialerPolicy.pick(found, for: address)?.peer, "free")
    }

    func testPickPrefersIrisOverBusy() {
        let found = [(peer: "busy", advert: advert(address, .busy)),
                     (peer: "iris", advert: advert(address, .irisClosed))]
        XCTAssertEqual(GateDialerPolicy.pick(found, for: address)?.peer, "iris")
    }

    func testPickIgnoresOtherAddresses() {
        let found = [(peer: "other", advert: advert(other, .available))]
        XCTAssertNil(GateDialerPolicy.pick(found, for: address))
    }

    func testPickReturnsBusyWhenOnlyBusy() {
        let found = [(peer: "other", advert: advert(other, .available)),
                     (peer: "busy", advert: advert(address, .busy))]
        XCTAssertEqual(GateDialerPolicy.pick(found, for: address)?.peer, "busy")
    }

    func testPeerNamesAreRandomAndAnonymous() {
        let a = MultipeerNames.makeDisplayName(), b = MultipeerNames.makeDisplayName()
        XCTAssertTrue(a.hasPrefix("dhd-"))
        XCTAssertEqual(a.count, 10)
        XCTAssertNotEqual(a, b)
    }
}

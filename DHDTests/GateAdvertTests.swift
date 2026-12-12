import XCTest
@testable import DHD

final class GateAdvertTests: XCTestCase {
    private let address = ["earth", "taurus", "cetus", "virgo", "leo", "lynx", "libra"]
    private let other = ["orion", "hydra", "gemini", "aries", "norma", "cra", "mic"]
    private let nonce = "0123456789abcdef"

    func testNonceIsSixteenHexCharsAndRandom() {
        let a = GateFingerprint.makeNonce(), b = GateFingerprint.makeNonce()
        XCTAssertEqual(a.count, 16)
        XCTAssertTrue(a.allSatisfy(\.isHexDigit))
        XCTAssertNotEqual(a, b)
    }

    func testFingerprintIsDeterministic() {
        XCTAssertEqual(GateFingerprint.fingerprint(of: address, nonce: nonce),
                       GateFingerprint.fingerprint(of: address, nonce: nonce))
        XCTAssertEqual(GateFingerprint.fingerprint(of: address, nonce: nonce).count, 16)
    }

    func testFingerprintDependsOnOrderAndNonce() {
        let base = GateFingerprint.fingerprint(of: address, nonce: nonce)
        XCTAssertNotEqual(base, GateFingerprint.fingerprint(of: address.reversed(), nonce: nonce))
        XCTAssertNotEqual(base, GateFingerprint.fingerprint(of: address, nonce: "fedcba9876543210"))
    }

    func testFingerprintHidesAddress() {
        let advert = GateAdvert(address: address, nonce: nonce, status: .available)
        let published = advert.discoveryInfo.values.joined(separator: " ")
        for slug in address {
            XCTAssertFalse(published.contains(slug), "Advert leaks \(slug)")
        }
    }

    func testDiscoveryInfoRoundTrip() {
        for status in [GateStatus.available, .busy, .irisClosed] {
            let advert = GateAdvert(address: address, nonce: nonce, status: status)
            XCTAssertEqual(GateAdvert(discoveryInfo: advert.discoveryInfo), advert)
        }
    }

    func testInvalidDiscoveryInfoIsNil() {
        var info = GateAdvert(address: address, nonce: nonce, status: .available).discoveryInfo
        XCTAssertNil(GateAdvert(discoveryInfo: nil))
        info["s"] = "x"
        XCTAssertNil(GateAdvert(discoveryInfo: info))
        info["s"] = "a"
        info["f"] = nil
        XCTAssertNil(GateAdvert(discoveryInfo: info))
    }

    func testMatches() {
        let advert = GateAdvert(address: address, nonce: nonce, status: .available)
        XCTAssertTrue(advert.matches(address))
        XCTAssertFalse(advert.matches(other))
    }

    func testProofDiffersFromFingerprintAndPerNonce() {
        let proof = GateFingerprint.proof(of: address, nonce: nonce)
        XCTAssertEqual(proof.count, 32)
        let fingerprintBytes = Data(GateFingerprint.fingerprint(of: address, nonce: nonce).utf8)
        XCTAssertNotEqual(proof.prefix(fingerprintBytes.count), fingerprintBytes)
        XCTAssertFalse(proof.map { String(format: "%02x", $0) }.joined()
            .hasPrefix(GateFingerprint.fingerprint(of: address, nonce: nonce)))
        XCTAssertNotEqual(proof, GateFingerprint.proof(of: address, nonce: "fedcba9876543210"))
    }

    func testDiscoveryInfoIsSmall() {
        let info = GateAdvert(address: address, nonce: nonce, status: .available).discoveryInfo
        let bytes = info.reduce(0) { $0 + $1.key.utf8.count + $1.value.utf8.count }
        XCTAssertLessThan(bytes, 400)
    }
}

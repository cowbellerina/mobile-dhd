import CryptoKit
import Foundation

/// Hashes of a gate address, so nearby phones never see the address itself.
///
/// A gate advertises a fresh random nonce and a fingerprint of its address under that nonce. A DHD that dialed the
/// address computes the same fingerprint to find the gate, then proves it knows the address with a second hash, the
/// proof, in its connection request. With about 16 billion possible addresses this keeps addresses out of sight, not
/// cryptographically secret.
enum GateFingerprint {
    /// 8 random bytes as lowercase hex.
    static func makeNonce() -> String {
        var generator = SystemRandomNumberGenerator()
        return (0..<8).map { _ in String(format: "%02x", UInt8.random(in: .min ... .max, using: &generator)) }.joined()
    }

    /// The first 16 hex characters of the address's SHA-256 under `nonce`.
    static func fingerprint(of address: DialingSequence, nonce: String) -> String {
        String(hash("f", address, nonce).map { String(format: "%02x", $0) }.joined().prefix(16))
    }

    /// The full SHA-256 of the address under `nonce`, distinct from the fingerprint.
    static func proof(of address: DialingSequence, nonce: String) -> Data {
        Data(hash("p", address, nonce))
    }

    private static func hash(_ purpose: String, _ address: DialingSequence, _ nonce: String) -> SHA256.Digest {
        SHA256.hash(data: Data("dhd-gate-v1|\(purpose)|\(nonce)|\(address.joined(separator: ","))".utf8))
    }
}

/// What a gate tells nearby DHDs about whether it can be dialed.
enum GateStatus: String, Sendable {
    case available = "a"
    case busy = "b"
    case irisClosed = "i"
}

/// The gate's MultipeerConnectivity discovery info.
struct GateAdvert: Equatable, Sendable {
    let nonce: String
    let fingerprint: String
    let status: GateStatus

    init(address: DialingSequence, nonce: String, status: GateStatus) {
        self.nonce = nonce
        self.fingerprint = GateFingerprint.fingerprint(of: address, nonce: nonce)
        self.status = status
    }

    /// `nil` if a key is missing or the status is unknown.
    init?(discoveryInfo: [String: String]?) {
        guard let info = discoveryInfo, let nonce = info["n"], let fingerprint = info["f"],
              let status = info["s"].flatMap(GateStatus.init(rawValue:)) else { return nil }
        self.nonce = nonce
        self.fingerprint = fingerprint
        self.status = status
    }

    var discoveryInfo: [String: String] {
        ["n": nonce, "f": fingerprint, "s": status.rawValue]
    }

    func matches(_ address: DialingSequence) -> Bool {
        GateFingerprint.fingerprint(of: address, nonce: nonce) == fingerprint
    }
}

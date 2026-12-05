import CryptoKit
import Foundation

/// The cryptography of the pairing exchange.
///
/// The iPhone commits to its key before it sees the Mac's key. Thus an attacker in the middle cannot search
/// for keys that give the same code on both sides. The code comes from the transcript of the public values only.
public enum PairingCrypto {
    /// The length of a nonce, in bytes.
    public static let nonceLength = 32

    /// Returns a random nonce.
    public static func makeNonce() -> Data {
        var generator = SystemRandomNumberGenerator()
        return Data((0..<nonceLength).map { _ in UInt8.random(in: .min ... .max, using: &generator) })
    }

    /// `SHA256(publicKey ‖ nonce)`.
    public static func commitment(publicKey: Data, nonce: Data) -> Data {
        Data(SHA256.hash(data: publicKey + nonce))
    }

    /// The hash of all public values of the exchange. Each field has a 4-byte length before it,
    /// so that two different field lists cannot give the same bytes.
    public static func transcript(
        deviceID: String, macID: String, iPhoneKey: Data, macKey: Data, iPhoneNonce: Data, macNonce: Data
    ) -> Data {
        var hash = SHA256()
        for field in [
            Data("MacRemote pairing v1".utf8), Data(deviceID.utf8), Data(macID.utf8), iPhoneKey, macKey, iPhoneNonce,
            macNonce,
        ] {
            var length = UInt32(field.count).bigEndian
            hash.update(data: Data(bytes: &length, count: 4))
            hash.update(data: field)
        }
        return Data(hash.finalize())
    }

    /// The 6-digit code from the transcript, 0...999,999.
    public static func code(transcript: Data) -> Int {
        let mac = HMAC<SHA256>.authenticationCode(for: Data("code".utf8), using: SymmetricKey(data: transcript))
        let value = Data(mac).prefix(4).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        return Int(value % 1_000_000)
    }

    /// The code as two groups of three digits, for example `482 913`.
    public static func formatCode(_ code: Int) -> String {
        let digits = String(format: "%06d", code)
        return "\(digits.prefix(3)) \(digits.suffix(3))"
    }

    /// The session key: HKDF-SHA256 of the shared secret, with the transcript as the salt.
    public static func pairingKey(shared: SharedSecret, transcript: Data) -> SymmetricKey {
        shared.hkdfDerivedSymmetricKey(
            using: SHA256.self, salt: transcript, sharedInfo: Data("MacRemote pairing key v1".utf8),
            outputByteCount: 32)
    }

    /// `HMAC-SHA256(key, "accepted" ‖ transcript)`.
    public static func confirmation(key: SymmetricKey, transcript: Data) -> Data {
        Data(HMAC<SHA256>.authenticationCode(for: Data("accepted".utf8) + transcript, using: key))
    }

    /// The iPhone's proof that it stored the same key. A different label from ``confirmation(key:transcript:)``,
    /// so that the Mac's own confirmation cannot be sent back.
    public static func deviceConfirmation(key: SymmetricKey, transcript: Data) -> Data {
        Data(HMAC<SHA256>.authenticationCode(for: Data("confirmed".utf8) + transcript, using: key))
    }

    static func publicKey(_ data: Data) throws(PairingError) -> Curve25519.KeyAgreement.PublicKey {
        do {
            return try Curve25519.KeyAgreement.PublicKey(rawRepresentation: data)
        } catch {
            throw .badKey
        }
    }

    static func sharedSecret(
        _ privateKey: Curve25519.KeyAgreement.PrivateKey, _ peer: Curve25519.KeyAgreement.PublicKey
    ) throws(PairingError) -> SharedSecret {
        do {
            return try privateKey.sharedSecretFromKeyAgreement(with: peer)
        } catch {
            throw .badKey
        }
    }
}

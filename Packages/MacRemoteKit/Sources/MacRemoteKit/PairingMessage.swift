import CryptoKit
import Foundation

/// A message of the pairing exchange. See ``PairingInitiator`` and ``PairingResponder``.
public enum PairingMessage: ChannelMessage {
    /// iPhone to Mac: a pairing request with a commitment to the iPhone's key and nonce.
    case request(deviceID: String, deviceName: String, commitment: Data)
    /// Mac to iPhone: the Mac's identity, public key and nonce.
    case challenge(macID: String, macName: String, publicKey: Data, nonce: Data)
    /// iPhone to Mac: the iPhone's public key and nonce, which must agree with the commitment.
    case reveal(publicKey: Data, nonce: Data)
    /// Mac to iPhone: the user allowed the pairing. The confirmation proves that the Mac has the same key.
    case accepted(confirmation: Data)
    /// Mac to iPhone: the user did not allow the pairing.
    case denied
    /// Mac to iPhone: the Mac pairs with another iPhone now.
    case busy
    /// iPhone to Mac: the iPhone stored the key. The proof shows that it has the same key. The Mac keeps the pairing
    /// only after this message.
    case confirmed(proof: Data)

    public static var heartbeat: PairingMessage? { nil }
}

/// An error that ends a pairing.
public enum PairingError: Error, Equatable, Sendable {
    /// A message arrived at the wrong time.
    case unexpectedMessage
    /// The revealed key and nonce do not agree with the commitment.
    case commitmentMismatch
    /// A public key is not a valid X25519 key.
    case badKey
    /// The Mac did not allow the pairing.
    case denied
    /// The Mac pairs with another iPhone now.
    case busy
    /// The confirmation of the other device is not valid.
    case badConfirmation
    /// The Mac that answered is not the Mac that the user chose.
    case unexpectedMac
    /// The request has a device ID that is not valid.
    case invalidRequest
}

/// The times that each side waits for the other.
public enum PairingTimeout {
    /// The longest wait for the next message of the exchange.
    public static let step: Duration = .seconds(10)
    /// The longest wait for the user's decision on the Mac.
    public static let decision: Duration = .seconds(60)
}

/// The result of a successful pairing, on one side.
public struct PairingResult: Sendable, Equatable {
    /// The ID of the other device.
    public let peerID: String
    /// The name of the other device.
    public let peerName: String
    /// The session key that both devices now have.
    public let key: SymmetricKey
    /// The code that both devices showed.
    public let code: Int

    public static func == (lhs: PairingResult, rhs: PairingResult) -> Bool {
        lhs.peerID == rhs.peerID && lhs.peerName == rhs.peerName && lhs.code == rhs.code
            && lhs.key.withUnsafeBytes { Data($0) } == rhs.key.withUnsafeBytes { Data($0) }
    }
}

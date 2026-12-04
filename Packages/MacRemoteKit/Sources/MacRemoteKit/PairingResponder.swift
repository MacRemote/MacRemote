import CryptoKit
import Foundation

/// The Mac side of the pairing exchange. It is a pure state machine: it does no network work.
public struct PairingResponder: Sendable {
    /// What the Mac does after a message from the iPhone.
    public enum Step: Sendable, Equatable {
        /// Send the message.
        case send(PairingMessage)
        /// Show the request and the code, and wait for the user's decision. Then call ``decide(allow:)``.
        case awaitingDecision(deviceName: String, code: Int)
    }

    private enum State: Sendable {
        case idle
        case challenged(deviceID: String, deviceName: String, commitment: Data)
        case awaitingDecision(deviceID: String, deviceName: String, key: SymmetricKey, transcript: Data, code: Int)
        case finished
    }

    private let macID: String
    private let macName: String
    private let privateKey: Curve25519.KeyAgreement.PrivateKey
    private let nonce: Data
    private var state = State.idle

    public init(
        macID: String, macName: String,
        privateKey: Curve25519.KeyAgreement.PrivateKey = .init(), nonce: Data = PairingCrypto.makeNonce()
    ) {
        self.macID = macID
        self.macName = macName
        self.privateKey = privateKey
        self.nonce = nonce
    }

    /// Handles a message from the iPhone.
    public mutating func receive(_ message: PairingMessage) throws(PairingError) -> Step {
        switch (state, message) {
        case (.idle, .request(let deviceID, let deviceName, let commitment)):
            state = .challenged(deviceID: deviceID, deviceName: deviceName, commitment: commitment)
            return .send(
                .challenge(
                    macID: macID, macName: macName, publicKey: privateKey.publicKey.rawRepresentation, nonce: nonce))
        case (.challenged(let deviceID, let deviceName, let commitment), .reveal(let iPhoneKey, let iPhoneNonce)):
            state = .finished
            guard PairingCrypto.commitment(publicKey: iPhoneKey, nonce: iPhoneNonce) == commitment else {
                throw .commitmentMismatch
            }
            let peer = try PairingCrypto.publicKey(iPhoneKey)
            let shared = try PairingCrypto.sharedSecret(privateKey, peer)
            let transcript = PairingCrypto.transcript(
                deviceID: deviceID, macID: macID, iPhoneKey: iPhoneKey, macKey: privateKey.publicKey.rawRepresentation,
                iPhoneNonce: iPhoneNonce, macNonce: nonce)
            let code = PairingCrypto.code(transcript: transcript)
            state = .awaitingDecision(
                deviceID: deviceID, deviceName: deviceName,
                key: PairingCrypto.pairingKey(shared: shared, transcript: transcript), transcript: transcript,
                code: code)
            return .awaitingDecision(deviceName: deviceName, code: code)
        default:
            state = .finished
            throw .unexpectedMessage
        }
    }

    /// Applies the user's decision. Returns the reply for the iPhone, and the result when the user allowed it.
    public mutating func decide(allow: Bool) throws(PairingError) -> (PairingMessage, PairingResult?) {
        guard case .awaitingDecision(let deviceID, let deviceName, let key, let transcript, let code) = state else {
            state = .finished
            throw .unexpectedMessage
        }
        state = .finished
        guard allow else { return (.denied, nil) }
        return (
            .accepted(confirmation: PairingCrypto.confirmation(key: key, transcript: transcript)),
            PairingResult(peerID: deviceID, peerName: deviceName, key: key, code: code)
        )
    }
}

import CryptoKit
import Foundation

/// The iPhone side of the pairing exchange. It is a pure state machine: it does no network work.
public struct PairingInitiator: Sendable {
    /// What the iPhone does after a message from the Mac.
    public enum Step: Sendable, Equatable {
        /// Send the message, and show the code.
        case send(PairingMessage, code: Int)
        /// The pairing is complete. Store the result, then send `confirm`. If the result cannot be stored, do not
        /// send it: then the Mac does not keep the pairing either.
        case paired(PairingResult, confirm: PairingMessage)
    }

    private enum State: Sendable {
        case idle
        case requested
        case revealed(macID: String, macName: String, key: SymmetricKey, transcript: Data, code: Int)
        case finished
    }

    private let deviceID: String
    private let deviceName: String
    private let expectedMacID: String?
    private let privateKey: Curve25519.KeyAgreement.PrivateKey
    private let nonce: Data
    private var state = State.idle

    /// - Parameter expectedMacID: the ID of the Mac that the user chose. A challenge from another Mac fails.
    public init(
        deviceID: String, deviceName: String, expectedMacID: String? = nil,
        privateKey: Curve25519.KeyAgreement.PrivateKey = .init(), nonce: Data = PairingCrypto.makeNonce()
    ) {
        self.deviceID = deviceID
        self.deviceName = deviceName
        self.expectedMacID = expectedMacID
        self.privateKey = privateKey
        self.nonce = nonce
    }

    private var publicKey: Data { privateKey.publicKey.rawRepresentation }

    /// The longest wait for the next message from the Mac. After the reveal, the user decides on the Mac.
    public var timeout: Duration {
        if case .revealed = state { return PairingTimeout.decision + PairingTimeout.step }
        return PairingTimeout.step
    }

    /// Returns the request, the first message of the exchange.
    public mutating func start() -> PairingMessage {
        state = .requested
        return .request(
            deviceID: deviceID, deviceName: deviceName,
            commitment: PairingCrypto.commitment(publicKey: publicKey, nonce: nonce))
    }

    /// Handles a message from the Mac.
    public mutating func receive(_ message: PairingMessage) throws(PairingError) -> Step {
        switch (state, message) {
        case (.requested, .challenge(let macID, let macName, let macKey, let macNonce)):
            if let expectedMacID, expectedMacID != macID {
                state = .finished
                throw .unexpectedMac
            }
            let peer = try PairingCrypto.publicKey(macKey)
            let shared = try PairingCrypto.sharedSecret(privateKey, peer)
            let transcript = PairingCrypto.transcript(
                deviceID: deviceID, macID: macID, iPhoneKey: publicKey, macKey: macKey, iPhoneNonce: nonce,
                macNonce: macNonce)
            let code = PairingCrypto.code(transcript: transcript)
            let key = PairingCrypto.pairingKey(shared: shared, transcript: transcript)
            state = .revealed(macID: macID, macName: macName, key: key, transcript: transcript, code: code)
            return .send(.reveal(publicKey: publicKey, nonce: nonce), code: code)
        case (.revealed(let macID, let macName, let key, let transcript, let code), .accepted(let confirmation)):
            state = .finished
            guard confirmation == PairingCrypto.confirmation(key: key, transcript: transcript) else {
                throw .badConfirmation
            }
            return .paired(
                PairingResult(peerID: macID, peerName: macName, key: key, code: code),
                confirm: .confirmed(proof: PairingCrypto.deviceConfirmation(key: key, transcript: transcript)))
        case (.requested, .denied), (.revealed, .denied):
            state = .finished
            throw .denied
        case (.requested, .busy):
            state = .finished
            throw .busy
        default:
            state = .finished
            throw .unexpectedMessage
        }
    }
}

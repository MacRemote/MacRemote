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
        /// The iPhone confirmed that it stored the key. Store the result.
        case paired(PairingResult)
    }

    private enum State: Sendable {
        case idle
        case challenged(deviceID: String, deviceName: String, commitment: Data)
        case awaitingDecision(deviceID: String, deviceName: String, key: SymmetricKey, transcript: Data, code: Int)
        case awaitingConfirmation(result: PairingResult, transcript: Data)
        case finished
    }

    /// The longest device name that the Mac shows.
    public static let maxDeviceNameLength = 64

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

    /// The pairing that the user allowed, while the Mac waits for the iPhone's confirmation. The Mac accepts its key
    /// already (``PendingPairings``).
    public var allowedResult: PairingResult? {
        if case .awaitingConfirmation(let result, _) = state { return result }
        return nil
    }

    /// Handles a message from the iPhone.
    public mutating func receive(_ message: PairingMessage) throws(PairingError) -> Step {
        switch (state, message) {
        case (.idle, .request(let deviceID, let deviceName, let commitment)):
            // The device ID becomes the PSK identity and the Keychain account, so it must be a UUID.
            guard let uuid = UUID(uuidString: deviceID) else {
                state = .finished
                throw .invalidRequest
            }
            state = .challenged(
                deviceID: uuid.uuidString, deviceName: Self.cleanName(deviceName), commitment: commitment)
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
        case (.awaitingConfirmation(let result, let transcript), .confirmed(let proof)):
            state = .finished
            guard proof == PairingCrypto.deviceConfirmation(key: result.key, transcript: transcript) else {
                throw .badConfirmation
            }
            return .paired(result)
        default:
            state = .finished
            throw .unexpectedMessage
        }
    }

    /// Makes a device name safe to show: no line breaks or control characters, one space between words,
    /// at most ``maxDeviceNameLength`` characters.
    static func cleanName(_ name: String) -> String {
        let words = name.unicodeScalars
            .map {
                CharacterSet.controlCharacters.contains($0) || CharacterSet.newlines.contains($0) ? " " : String($0)
            }
            .joined()
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        let short = String(words.prefix(maxDeviceNameLength))
        return short.isEmpty ? "iPhone" : short
    }

    /// Applies the user's decision and returns the reply for the iPhone. After an allow, the Mac waits for the
    /// iPhone's confirmation (``Step/paired(_:)``) before it stores the pairing.
    public mutating func decide(allow: Bool) throws(PairingError) -> PairingMessage {
        guard case .awaitingDecision(let deviceID, let deviceName, let key, let transcript, let code) = state else {
            state = .finished
            throw .unexpectedMessage
        }
        guard allow else {
            state = .finished
            return .denied
        }
        state = .awaitingConfirmation(
            result: PairingResult(peerID: deviceID, peerName: deviceName, key: key, code: code),
            transcript: transcript)
        return .accepted(confirmation: PairingCrypto.confirmation(key: key, transcript: transcript))
    }
}

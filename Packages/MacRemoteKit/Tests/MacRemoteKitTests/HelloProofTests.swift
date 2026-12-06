import CryptoKit
import Foundation
import Testing

@testable import MacRemoteKit

/// The hello proof binds the device ID of the hello to the pairing key of the TLS session. Before, an iPhone with
/// its own valid key could claim the ID of another paired iPhone.
struct HelloProofTests {
    private let keyA = SymmetricKey(data: Data(repeating: 1, count: 32))
    private let keyB = SymmetricKey(data: Data(repeating: 2, count: 32))
    private let secret = Data(repeating: 9, count: 32)

    @Test func proofWithTheRightKeyIsValid() {
        let proof = RemoteService.helloProof(key: keyA, sessionSecret: secret)
        #expect(RemoteService.isValidHelloProof(proof, key: keyA, sessionSecret: secret))
    }

    @Test func proofWithAnotherKeyIsNotValid() {
        let proof = RemoteService.helloProof(key: keyA, sessionSecret: secret)
        #expect(!RemoteService.isValidHelloProof(proof, key: keyB, sessionSecret: secret))
    }

    /// A proof from another session cannot be sent again.
    @Test func proofFromAnotherSessionIsNotValid() {
        let proof = RemoteService.helloProof(key: keyA, sessionSecret: Data(repeating: 8, count: 32))
        #expect(!RemoteService.isValidHelloProof(proof, key: keyA, sessionSecret: secret))
    }
}

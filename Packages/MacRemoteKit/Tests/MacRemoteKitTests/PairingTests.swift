import CryptoKit
import Foundation
import Testing

@testable import MacRemoteKit

private func fixedKey(_ byte: UInt8) -> Curve25519.KeyAgreement.PrivateKey {
    try! Curve25519.KeyAgreement.PrivateKey(rawRepresentation: Data(repeating: byte, count: 32))
}

private func makeInitiator(key: UInt8 = 1, nonce: UInt8 = 11) -> PairingInitiator {
    PairingInitiator(
        deviceID: "6B29FC40-CA47-1067-B31D-00DD010662DA", deviceName: "Tom's iPhone", privateKey: fixedKey(key),
        nonce: Data(repeating: nonce, count: 32))
}

private func makeResponder(key: UInt8 = 2, nonce: UInt8 = 22) -> PairingResponder {
    PairingResponder(
        macID: "mac-id", macName: "Tom's MacBook Air", privateKey: fixedKey(key),
        nonce: Data(repeating: nonce, count: 32))
}

private func keyBytes(_ key: SymmetricKey) -> Data {
    key.withUnsafeBytes { Data($0) }
}

/// Runs the exchange until the Mac waits for the user's decision.
private func runUntilDecision(
    _ initiator: inout PairingInitiator, _ responder: inout PairingResponder
) throws -> (iPhoneCode: Int, macCode: Int, deviceName: String) {
    guard case .send(let challenge) = try responder.receive(initiator.start()) else {
        throw PairingError.unexpectedMessage
    }
    guard case .send(let reveal, let iPhoneCode) = try initiator.receive(challenge) else {
        throw PairingError.unexpectedMessage
    }
    guard case .awaitingDecision(let name, let macCode) = try responder.receive(reveal) else {
        throw PairingError.unexpectedMessage
    }
    return (iPhoneCode, macCode, name)
}

@Test func fullExchangeAgreesOnCodeAndKey() throws {
    var initiator = makeInitiator()
    var responder = makeResponder()
    let (iPhoneCode, macCode, name) = try runUntilDecision(&initiator, &responder)
    #expect(iPhoneCode == macCode)
    #expect(name == "Tom's iPhone")

    let reply = try responder.decide(allow: true)
    guard case .paired(let iPhoneResult, let confirm) = try initiator.receive(reply) else {
        Issue.record("The iPhone must finish the pairing")
        return
    }
    guard case .paired(let mac) = try responder.receive(confirm) else {
        Issue.record("The Mac must finish the pairing after the iPhone's confirmation")
        return
    }
    #expect(keyBytes(mac.key) == keyBytes(iPhoneResult.key))
    #expect(keyBytes(mac.key).count == 32)
    #expect(mac.peerID == "6B29FC40-CA47-1067-B31D-00DD010662DA" && mac.peerName == "Tom's iPhone")
    #expect(iPhoneResult.peerID == "mac-id" && iPhoneResult.peerName == "Tom's MacBook Air")
    #expect(mac.code == iPhoneResult.code)
}

@Test func manInTheMiddleGivesDifferentCodes() throws {
    var phone = makeInitiator(key: 1, nonce: 11)
    var mac = makeResponder(key: 2, nonce: 22)
    // The attacker acts as a Mac toward the phone, and as a phone toward the Mac.
    var fakeMac = PairingResponder(
        macID: "mac-id", macName: "Tom's MacBook Air", privateKey: fixedKey(3), nonce: Data(repeating: 33, count: 32))
    var fakePhone = PairingInitiator(
        deviceID: "6B29FC40-CA47-1067-B31D-00DD010662DA", deviceName: "Tom's iPhone", privateKey: fixedKey(4),
        nonce: Data(repeating: 44, count: 32))

    let phoneSide = try runUntilDecision(&phone, &fakeMac)
    let macSide = try runUntilDecision(&fakePhone, &mac)
    #expect(phoneSide.iPhoneCode != macSide.macCode)
}

@Test func wrongRevealFailsCommitment() throws {
    var initiator = makeInitiator()
    var responder = makeResponder()
    _ = try responder.receive(initiator.start())
    let forged = PairingMessage.reveal(
        publicKey: fixedKey(9).publicKey.rawRepresentation, nonce: Data(repeating: 11, count: 32))
    #expect(throws: PairingError.commitmentMismatch) { try responder.receive(forged) }
}

@Test func outOfOrderMessageFails() throws {
    var responder = makeResponder()
    let reveal = PairingMessage.reveal(publicKey: fixedKey(1).publicKey.rawRepresentation, nonce: Data(count: 32))
    #expect(throws: PairingError.unexpectedMessage) { try responder.receive(reveal) }

    var initiator = makeInitiator()
    var other = makeResponder()
    guard case .send(let challenge) = try other.receive(initiator.start()) else { return }
    _ = try initiator.receive(challenge)
    #expect(throws: PairingError.unexpectedMessage) { try initiator.receive(challenge) }
}

@Test func secondRequestFails() throws {
    var initiator = makeInitiator()
    var responder = makeResponder()
    let request = initiator.start()
    _ = try responder.receive(request)
    #expect(throws: PairingError.unexpectedMessage) { try responder.receive(request) }
}

@Test func decisionBeforeRevealFails() throws {
    var responder = makeResponder()
    #expect(throws: PairingError.unexpectedMessage) { try responder.decide(allow: true) }
}

@Test func badPublicKeyFails() throws {
    var initiator = makeInitiator()
    _ = initiator.start()
    let challenge = PairingMessage.challenge(
        macID: "mac-id", macName: "Mac", publicKey: Data([1, 2, 3]), nonce: Data(count: 32))
    #expect(throws: PairingError.badKey) { try initiator.receive(challenge) }
}

@Test func denialEndsPairing() throws {
    var initiator = makeInitiator()
    var responder = makeResponder()
    _ = try runUntilDecision(&initiator, &responder)
    let reply = try responder.decide(allow: false)
    #expect(reply == .denied)
    #expect(throws: PairingError.denied) { try initiator.receive(reply) }
}

@Test func forgedConfirmationFails() throws {
    var initiator = makeInitiator()
    var responder = makeResponder()
    _ = try runUntilDecision(&initiator, &responder)
    #expect(throws: PairingError.badConfirmation) {
        try initiator.receive(.accepted(confirmation: Data(repeating: 7, count: 32)))
    }
}

@Test func codeFormatting() {
    #expect(PairingCrypto.formatCode(7) == "000 007")
    #expect(PairingCrypto.formatCode(482_913) == "482 913")
}

@Test func codeIsInRange() {
    for byte in UInt8(0)..<20 {
        let code = PairingCrypto.code(transcript: Data(repeating: byte, count: 32))
        #expect((0..<1_000_000).contains(code))
    }
}

@Test func initiatorRejectsAnotherMac() throws {
    var initiator = PairingInitiator(
        deviceID: "6B29FC40-CA47-1067-B31D-00DD010662DA", deviceName: "Phone", expectedMacID: "the-chosen-mac",
        privateKey: fixedKey(1),
        nonce: Data(repeating: 11, count: 32))
    var responder = makeResponder()  // macID "mac-id"
    guard case .send(let challenge) = try responder.receive(initiator.start()) else { return }
    #expect(throws: PairingError.unexpectedMac) { try initiator.receive(challenge) }
}

@Test func responderRejectsAnInvalidDeviceID() throws {
    var responder = makeResponder()
    let request = PairingMessage.request(deviceID: "not a uuid", deviceName: "Phone", commitment: Data(count: 32))
    #expect(throws: PairingError.invalidRequest) { try responder.receive(request) }
}

@Test func responderCleansTheDeviceName() throws {
    let deviceID = UUID().uuidString
    var initiator = PairingInitiator(
        deviceID: deviceID, deviceName: "Evil\nMacBook wants nothing.\r" + String(repeating: "x", count: 100),
        privateKey: fixedKey(1), nonce: Data(repeating: 11, count: 32))
    var responder = makeResponder()
    guard case .send(let challenge) = try responder.receive(initiator.start()),
        case .send(let reveal, _) = try initiator.receive(challenge),
        case .awaitingDecision(let name, _) = try responder.receive(reveal)
    else {
        Issue.record("The exchange must reach the decision")
        return
    }
    #expect(!name.contains("\n") && !name.contains("\r"))
    #expect(name.count <= PairingResponder.maxDeviceNameLength)
    #expect(name.hasPrefix("Evil MacBook"))
}

/// The Mac keeps the pairing only after the iPhone confirms that it has the key. Before, a lost `accepted` (or a
/// failed save on the iPhone) left a record on the Mac that no iPhone could use.
@Test func macNeedsTheIPhoneConfirmation() throws {
    var initiator = makeInitiator()
    var responder = makeResponder()
    _ = try runUntilDecision(&initiator, &responder)
    _ = try responder.decide(allow: true)
    #expect(throws: PairingError.badConfirmation) {
        try responder.receive(.confirmed(proof: Data(repeating: 7, count: 32)))
    }
}

@Test func confirmationBeforeTheDecisionFails() throws {
    var initiator = makeInitiator()
    var responder = makeResponder()
    _ = try runUntilDecision(&initiator, &responder)
    #expect(throws: PairingError.unexpectedMessage) {
        try responder.receive(.confirmed(proof: Data(repeating: 7, count: 32)))
    }
}

/// A Mac that pairs with another iPhone says so: the iPhone shows "busy", not "did not allow".
@Test func busyMacIsReported() throws {
    var initiator = makeInitiator()
    _ = initiator.start()
    #expect(throws: PairingError.busy) { try initiator.receive(.busy) }
}

/// The iPhone waits one step time for each Mac message, and longer while the user decides on the Mac.
@Test func initiatorTimeoutFollowsTheStep() throws {
    var initiator = makeInitiator()
    var responder = makeResponder()
    #expect(initiator.timeout == PairingTimeout.step)
    guard case .send(let challenge) = try responder.receive(initiator.start()) else {
        throw PairingError.unexpectedMessage
    }
    #expect(initiator.timeout == PairingTimeout.step)
    _ = try initiator.receive(challenge)
    #expect(initiator.timeout == PairingTimeout.decision + PairingTimeout.step)
}

/// After Allow, the Mac gets the result at once, so that it can accept the key before the confirmation.
@Test func allowedResultWaitsForTheConfirmation() throws {
    var initiator = makeInitiator()
    var responder = makeResponder()
    _ = try runUntilDecision(&initiator, &responder)
    #expect(responder.allowedResult == nil)
    _ = try responder.decide(allow: true)
    #expect(responder.allowedResult?.peerID == "6B29FC40-CA47-1067-B31D-00DD010662DA")
}

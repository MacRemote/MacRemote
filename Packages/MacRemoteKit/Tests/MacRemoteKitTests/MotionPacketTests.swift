import CryptoKit
import Foundation
import Testing

@testable import MacRemoteKit

private let pairingKey = SymmetricKey(data: Data(repeating: 7, count: 32))
private let token = Data([1, 2, 3, 4, 5, 6, 7, 8])
private let salt = Data(repeating: 9, count: 32)
private let sample = MotionSample(hold: 3, seq: 41, x: -12.5, y: 7.25)

struct MotionPacketTests {
    private let session = MotionSession(pairingKey: pairingKey, token: token, salt: salt)

    @Test func roundTrip() {
        #expect(session.open(session.seal(sample)) == sample)
    }

    @Test func packetIs49Bytes() {
        let packet = session.seal(sample)
        #expect(packet.count == 49)
        #expect(packet.first == 1)
        #expect(packet.subdata(in: 1..<9) == token)
    }

    @Test func tamperedHeaderFails() {
        var packet = session.seal(sample)
        packet[16] ^= 0x01
        #expect(session.open(packet) == nil)
    }

    @Test func tamperedBodyFails() {
        var packet = session.seal(sample)
        packet[20] ^= 0x01
        #expect(session.open(packet) == nil)
    }

    /// A new salt gives a new key: a packet of one session does not open in another.
    @Test func otherSessionCannotOpen() {
        let packet = session.seal(sample)
        let otherSalt = MotionSession(pairingKey: pairingKey, token: token, salt: Data(repeating: 8, count: 32))
        let otherKey = MotionSession(
            pairingKey: SymmetricKey(data: Data(repeating: 6, count: 32)), token: token, salt: salt)
        #expect(otherSalt.open(packet) == nil)
        #expect(otherKey.open(packet) == nil)
    }

    @Test func wrongTokenFails() {
        let other = MotionSession(pairingKey: pairingKey, token: Data(repeating: 0, count: 8), salt: salt)
        #expect(session.open(other.seal(sample)) == nil)
    }

    @Test func shortPacketFails() {
        #expect(session.open(Data(count: 10)) == nil)
        #expect(session.open(Data()) == nil)
    }

    @Test func randomSessionsDiffer() {
        let a = MotionSession.random(pairingKey: pairingKey)
        let b = MotionSession.random(pairingKey: pairingKey)
        #expect(a.salt.count == 32)
        #expect(a.session.token.count == 8)
        #expect(a.salt != b.salt)
        #expect(a.session.token != b.session.token)
    }

    @Test func bluetoothNameIs16Hex() {
        #expect(session.bluetoothName.count == 16)
        #expect(session.bluetoothName.allSatisfy { "0123456789abcdef".contains($0) })
    }

    /// Each session advertises its own Bluetooth name, so the Mac connects only to the phone of its session.
    @Test func bluetoothNameDiffersPerSession() {
        let same = MotionSession(pairingKey: pairingKey, token: token, salt: salt)
        let other = MotionSession(pairingKey: pairingKey, token: token, salt: Data(repeating: 8, count: 32))
        #expect(same.bluetoothName == session.bluetoothName)
        #expect(other.bluetoothName != session.bluetoothName)
    }
}

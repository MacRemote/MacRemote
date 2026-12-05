import CryptoKit
import Foundation

/// One motion sample of a hold: the total pointer movement in points since the hold started.
public struct MotionSample: Equatable, Sendable {
    /// The hold ID. Hold IDs count from 1 in each session.
    public var hold: UInt32
    /// The sample number in the hold, from 1.
    public var seq: UInt32
    public var x: Double
    public var y: Double

    public init(hold: UInt32, seq: UInt32, x: Double, y: Double) {
        self.hold = hold
        self.seq = seq
        self.x = x
        self.y = y
    }
}

/// Seals and opens the motion packets of one session.
///
/// Packet layout (49 bytes): version (1), session token (8), hold (4, big endian), seq (4, big endian), then the
/// sealed x and y (two big-endian Float64) and the tag (16). The first 17 bytes are the additional authenticated
/// data. The nonce is 4 zero bytes, the hold and the seq.
///
/// The key comes from the pairing key and a random salt of the session (HKDF-SHA256). Thus each session has its
/// own key: a nonce never repeats under one key, and a packet of one session does not open in another.
public struct MotionSession: Sendable {
    public static let version: UInt8 = 1
    public static let tokenLength = 8
    public static let saltLength = 32
    static let headerLength = 17
    static let packetLength = 49
    private static let info = Data("macremote-motion".utf8)

    /// The session token. It tells the Mac which session a packet belongs to.
    public let token: Data
    /// The Bluetooth name that the phone advertises in this session: 16 hex characters from the pairing key and
    /// the salt. The Mac connects only to the phone with this name. A new session has a new name, so the name
    /// does not identify the phone over time.
    public let bluetoothName: String
    private let key: SymmetricKey
    private static let bluetoothNameInfo = Data("macremote-ble-name".utf8)

    public init(pairingKey: SymmetricKey, token: Data, salt: Data) {
        self.token = token
        key = HKDF<SHA256>.deriveKey(inputKeyMaterial: pairingKey, salt: salt, info: Self.info, outputByteCount: 32)
        let name = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: pairingKey, salt: salt, info: Self.bluetoothNameInfo, outputByteCount: 8)
        bluetoothName = name.withUnsafeBytes { $0.map { String(format: "%02x", $0) }.joined() }
    }

    /// Makes a session with a random token and a random salt. The Mac sends both to the phone over TLS.
    public static func random(pairingKey: SymmetricKey) -> (session: MotionSession, salt: Data) {
        let token = randomBytes(tokenLength)
        let salt = randomBytes(saltLength)
        return (MotionSession(pairingKey: pairingKey, token: token, salt: salt), salt)
    }

    public func seal(_ sample: MotionSample) -> Data {
        let header = header(hold: sample.hold, seq: sample.seq)
        var body = Data(capacity: 16)
        body.appendBigEndian(sample.x.bitPattern)
        body.appendBigEndian(sample.y.bitPattern)
        do {
            let box = try ChaChaPoly.seal(
                body, using: key, nonce: nonce(hold: sample.hold, seq: sample.seq), authenticating: header)
            return header + box.ciphertext + box.tag
        } catch {
            preconditionFailure("ChaChaPoly.seal failed with a 12-byte nonce: \(error)")
        }
    }

    /// Opens a packet. Returns `nil` when the packet is not a valid packet of this session.
    public func open(_ packet: Data) -> MotionSample? {
        let packet = Data(packet)
        guard packet.count == Self.packetLength, packet[0] == Self.version,
            packet[1..<9] == token
        else { return nil }
        let hold = packet.bigEndianUInt32(at: 9)
        let seq = packet.bigEndianUInt32(at: 13)
        let header = packet.prefix(Self.headerLength)
        guard
            let box = try? ChaChaPoly.SealedBox(
                nonce: nonce(hold: hold, seq: seq), ciphertext: packet[17..<33], tag: packet[33..<49]),
            let body = try? ChaChaPoly.open(box, using: key, authenticating: header)
        else { return nil }
        let x = Double(bitPattern: body.bigEndianUInt64(at: 0))
        let y = Double(bitPattern: body.bigEndianUInt64(at: 8))
        return MotionSample(hold: hold, seq: seq, x: x, y: y)
    }

    private func header(hold: UInt32, seq: UInt32) -> Data {
        var header = Data([Self.version])
        header.append(token)
        header.appendBigEndian(hold)
        header.appendBigEndian(seq)
        return header
    }

    private func nonce(hold: UInt32, seq: UInt32) -> ChaChaPoly.Nonce {
        var bytes = Data(count: 4)
        bytes.appendBigEndian(hold)
        bytes.appendBigEndian(seq)
        // 12 bytes is the nonce size of ChaCha20-Poly1305, so this cannot fail.
        guard let nonce = try? ChaChaPoly.Nonce(data: bytes) else { preconditionFailure("Nonce is not 12 bytes.") }
        return nonce
    }

    private static func randomBytes(_ count: Int) -> Data {
        var generator = SystemRandomNumberGenerator()
        return Data((0..<count).map { _ in UInt8.random(in: .min ... .max, using: &generator) })
    }
}

extension Data {
    fileprivate mutating func appendBigEndian<T: FixedWidthInteger>(_ value: T) {
        Swift.withUnsafeBytes(of: value.bigEndian) { append(contentsOf: $0) }
    }

    fileprivate func bigEndianUInt32(at offset: Int) -> UInt32 {
        self[offset..<offset + 4].reduce(0) { $0 << 8 | UInt32($1) }
    }

    fileprivate func bigEndianUInt64(at offset: Int) -> UInt64 {
        self[offset..<offset + 8].reduce(0) { $0 << 8 | UInt64($1) }
    }
}

import CryptoKit
import Foundation
import Network

/// Shared settings for the MacRemote network services.
public enum RemoteService {
    /// The Bonjour service type of sessions. The Mac advertises it all the time.
    public static let bonjourType = "_macremote._tcp"
    /// The Bonjour service type of pairing. The Mac advertises it only while its pairing window is open.
    public static let pairingBonjourType = "_macremote-pair._tcp"
    /// The TXT record key of the Mac's ID.
    public static let macIDKey = "id"

    /// The TLS cipher suite TLS_ECDHE_PSK_WITH_CHACHA20_POLY1305_SHA256 (RFC 7905). The ephemeral key exchange gives
    /// forward secrecy: a pairing key that leaks later does not open a recorded session. Apple's TLS 1.3 does not
    /// accept an external PSK, so the session uses TLS 1.2.
    private static let pskCipherSuite: UInt16 = 0xCCAC

    /// The label and length of ``FramedChannel/sessionSecret``.
    static let sessionSecretLabel = "EXPORTER-MacRemote-hello"
    static let sessionSecretLength = 32

    /// The proof in the hello: an HMAC of the session secret with the pairing key of the device.
    public static func helloProof(key: SymmetricKey, sessionSecret: Data) -> Data {
        Data(HMAC<SHA256>.authenticationCode(for: Data("hello".utf8) + sessionSecret, using: key))
    }

    public static func isValidHelloProof(_ proof: Data, key: SymmetricKey, sessionSecret: Data) -> Bool {
        HMAC<SHA256>.isValidAuthenticationCode(proof, authenticating: Data("hello".utf8) + sessionSecret, using: key)
    }

    /// The TXT record that the Mac adds to both services, so the iPhone can match them.
    public static func txtRecord(macID: String) -> NWTXTRecord {
        NWTXTRecord([macIDKey: macID])
    }

    /// Parameters for an iPhone session. The PSK identity is the iPhone's ID, and the key is its pairing key.
    public static func clientParameters(deviceID: String, key: SymmetricKey, peerToPeer: Bool) -> NWParameters {
        sessionParameters(keys: [deviceID: key], peerToPeer: peerToPeer)
    }

    /// Parameters for the Mac's session listener. It accepts each paired iPhone with that iPhone's own key.
    /// A connection with an unknown identity or a wrong key fails in the TLS handshake.
    public static func serverParameters(keys: [String: SymmetricKey], peerToPeer: Bool) -> NWParameters {
        guard !keys.isEmpty else {
            // TLS needs at least one key. A random key that no device has accepts nothing.
            return sessionParameters(keys: [UUID().uuidString: SymmetricKey(size: .bits256)], peerToPeer: peerToPeer)
        }
        return sessionParameters(keys: keys, peerToPeer: peerToPeer)
    }

    /// Parameters for the pairing exchange: plain TCP. The pairing protocol protects itself.
    public static func pairingParameters(peerToPeer: Bool) -> NWParameters {
        let parameters = NWParameters(tls: nil, tcp: tcpOptions())
        parameters.includePeerToPeer = peerToPeer
        return parameters
    }

    /// Parameters for motion packets: plain UDP. Each packet is sealed with the motion key of the session.
    public static func motionParameters(peerToPeer: Bool) -> NWParameters {
        let parameters = NWParameters.udp
        parameters.includePeerToPeer = peerToPeer
        return parameters
    }

    private static func sessionParameters(keys: [String: SymmetricKey], peerToPeer: Bool) -> NWParameters {
        let tls = NWProtocolTLS.Options()
        let security = tls.securityProtocolOptions
        for (identity, key) in keys.sorted(by: { $0.key < $1.key }) {
            let secret = key.withUnsafeBytes { DispatchData(bytes: $0) }
            let identityData = Data(identity.utf8).withUnsafeBytes { DispatchData(bytes: $0) }
            sec_protocol_options_add_pre_shared_key(
                security, secret as __DispatchData, identityData as __DispatchData)
        }
        if let suite = tls_ciphersuite_t(rawValue: pskCipherSuite) {
            sec_protocol_options_append_tls_ciphersuite(security, suite)
        }
        sec_protocol_options_set_min_tls_protocol_version(security, .TLSv12)
        sec_protocol_options_set_max_tls_protocol_version(security, .TLSv12)

        let parameters = NWParameters(tls: tls, tcp: tcpOptions())
        parameters.includePeerToPeer = peerToPeer
        return parameters
    }

    private static func tcpOptions() -> NWProtocolTCP.Options {
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 2
        tcp.keepaliveInterval = 1
        tcp.keepaliveCount = 3
        tcp.connectionDropTime = 5
        return tcp
    }
}

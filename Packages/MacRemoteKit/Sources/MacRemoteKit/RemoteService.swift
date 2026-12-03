import CryptoKit
import Foundation
import Network

/// Shared settings for the MacRemote network service.
public enum RemoteService {
    /// The Bonjour service type that the Mac advertises.
    public static let bonjourType = "_macremote._tcp"

    /// The TLS cipher suite TLS_PSK_WITH_AES_128_GCM_SHA256 (RFC 5487).
    private static let pskCipherSuite: UInt16 = 0x00A8
    private static let pskIdentity = "MacRemote"
    private static let pskLabel = "MacRemote PSK v1"

    /// Returns a random 6-digit passcode.
    public static func makePasscode() -> String {
        String(format: "%06d", Int.random(in: 0...999_999))
    }

    /// Returns connection parameters that encrypt and authenticate the session with a key from `passcode`.
    ///
    /// Both sides must use the same passcode. Otherwise, the TLS handshake fails and no data passes.
    public static func parameters(passcode: String) -> NWParameters {
        let tls = NWProtocolTLS.Options()
        let key = SymmetricKey(data: Data(passcode.utf8))
        let code = HMAC<SHA256>.authenticationCode(for: Data(pskLabel.utf8), using: key)
        let secret = code.withUnsafeBytes { DispatchData(bytes: $0) }
        let identity = Data(pskIdentity.utf8).withUnsafeBytes { DispatchData(bytes: $0) }
        let security = tls.securityProtocolOptions
        sec_protocol_options_add_pre_shared_key(security, secret as __DispatchData, identity as __DispatchData)
        if let suite = tls_ciphersuite_t(rawValue: pskCipherSuite) {
            sec_protocol_options_append_tls_ciphersuite(security, suite)
        }
        sec_protocol_options_set_min_tls_protocol_version(security, .TLSv12)
        sec_protocol_options_set_max_tls_protocol_version(security, .TLSv12)

        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 2
        tcp.keepaliveInterval = 1
        tcp.keepaliveCount = 3
        tcp.connectionDropTime = 5

        let parameters = NWParameters(tls: tls, tcp: tcp)
        parameters.includePeerToPeer = true
        return parameters
    }
}

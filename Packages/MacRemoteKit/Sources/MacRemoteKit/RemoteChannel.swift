import Foundation
import Network

/// A message type that a ``FramedChannel`` can carry.
public protocol ChannelMessage: Codable, Sendable, Equatable {
    /// The heartbeat message. The channel sends and consumes it, so it never reaches the app.
    /// `nil` means that the message type has no heartbeat.
    static var heartbeat: Self? { get }
}

/// How often the channel sends a heartbeat, and how long it waits for any data before it fails.
public struct ChannelHeartbeat: Sendable {
    public var interval: Duration
    public var timeout: Duration

    public init(interval: Duration, timeout: Duration) {
        self.interval = interval
        self.timeout = timeout
    }

    public static let standard = ChannelHeartbeat(interval: .milliseconds(500), timeout: .seconds(3))
}

/// The channel for session messages.
public typealias RemoteChannel = FramedChannel<RemoteMessage>

/// Sends and receives framed messages on one network connection.
///
/// All connection work runs on one private serial queue. That queue protects the mutable state,
/// so the class is safe to use from any thread.
public final class FramedChannel<Message: ChannelMessage>: @unchecked Sendable {
    /// The state of the channel.
    public enum State: Equatable, Sendable {
        case connecting
        case ready
        /// The peer refused the TLS handshake before the session was ready: the key is wrong or unknown.
        case rejected(String)
        case failed(String)
        case cancelled
    }

    public typealias Heartbeat = ChannelHeartbeat

    private let connection: NWConnection
    private let queue = DispatchQueue(label: "MacRemote.RemoteChannel")
    // Accessed only on `queue`.
    private var decoder = MessageDecoder<Message>()
    private var hasFailed = false
    private var isReady = false
    private var lastReceived = DispatchTime.now()
    private var heartbeatTimer: DispatchSourceTimer?

    /// A secret that only the two ends of this TLS session know (the TLS exporter, RFC 5705), or `nil` before the
    /// connection is ready.
    public var sessionSecret: Data? {
        guard let metadata = tlsMetadata else { return nil }
        let label = RemoteService.sessionSecretLabel
        guard
            let secret = label.withCString({
                sec_protocol_metadata_create_secret(metadata, label.utf8.count, $0, RemoteService.sessionSecretLength)
            })
        else { return nil }
        return Data(secret as DispatchData)
    }

    /// The negotiated TLS cipher suite, or `nil` before the connection is ready.
    var tlsCipherSuite: UInt16? {
        tlsMetadata.map { sec_protocol_metadata_get_negotiated_tls_ciphersuite($0).rawValue }
    }

    private var tlsMetadata: sec_protocol_metadata_t? {
        (connection.metadata(definition: NWProtocolTLS.definition) as? NWProtocolTLS.Metadata)?
            .securityProtocolMetadata
    }

    public init(connection: NWConnection) {
        self.connection = connection
    }

    /// Starts the connection. The handlers run on the channel's private queue.
    public func start(
        heartbeat: Heartbeat? = .standard,
        onState: @escaping @Sendable (State) -> Void,
        onMessage: @escaping @Sendable (Message) -> Void
    ) {
        connection.stateUpdateHandler = { [self] state in
            switch state {
            case .setup, .preparing:
                onState(.connecting)
            case .waiting(let error):
                // After the session was ready, a wait means the link is gone. Stale input must not arrive later.
                if isReady {
                    fail("The connection was lost: \(error.localizedDescription)", onState: onState)
                } else if case .tls = error {
                    // A TLS error before the session is ready does not go away with a retry.
                    reject(error.localizedDescription, onState: onState)
                } else {
                    onState(.connecting)
                }
            case .ready:
                isReady = true
                lastReceived = .now()
                startHeartbeat(heartbeat, onState: onState)
                onState(.ready)
            case .failed(let error):
                if !isReady, case .tls = error {
                    reject(error.localizedDescription, onState: onState)
                } else {
                    fail(error.localizedDescription, onState: onState)
                }
            case .cancelled:
                stopHeartbeat()
                if !hasFailed { onState(.cancelled) }
            @unknown default:
                break
            }
        }
        receive(onState: onState, onMessage: onMessage)
        connection.start(queue: queue)
    }

    /// Sends one message. Messages sent before the connection is ready wait in the queue.
    public func send(_ message: Message) {
        guard let frame = try? MessageFraming.encode(message) else { return }
        connection.send(content: frame, completion: .idempotent)
    }

    /// Tells if the connection uses a peer-to-peer Wi-Fi interface (AWDL). It is `false` before the connection
    /// is ready.
    public var usesPeerToPeer: Bool {
        guard let path = connection.currentPath else { return false }
        var names = path.availableInterfaces.map(\.name)
        if case .hostPort(.ipv6(let address), _) = path.remoteEndpoint, let name = address.interface?.name {
            names.append(name)
        }
        return names.contains { $0.hasPrefix("awdl") || $0.hasPrefix("llw") }
    }

    /// The address of the other device, or `nil` before the connection is ready.
    public var remoteHost: NWEndpoint.Host? {
        if case .hostPort(let host, _) = connection.currentPath?.remoteEndpoint { return host }
        return nil
    }

    /// Closes the connection.
    public func cancel() {
        connection.cancel()
    }

    private func receive(
        onState: @escaping @Sendable (State) -> Void,
        onMessage: @escaping @Sendable (Message) -> Void
    ) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [self] data, _, isComplete, error in
            if let data, !data.isEmpty {
                lastReceived = .now()
                do {
                    for message in try decoder.append(data) where message != Message.heartbeat {
                        onMessage(message)
                    }
                } catch {
                    fail("The peer sent data that is not valid.", onState: onState)
                    return
                }
            }
            if isComplete {
                connection.cancel()
            } else if error == nil {
                receive(onState: onState, onMessage: onMessage)
            }
        }
    }

    private func startHeartbeat(_ heartbeat: Heartbeat?, onState: @escaping @Sendable (State) -> Void) {
        guard let heartbeat, let ping = Message.heartbeat, heartbeatTimer == nil else { return }
        let interval = Self.dispatchInterval(heartbeat.interval)
        let timeout = Self.dispatchInterval(heartbeat.timeout)
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + interval, repeating: interval)
        timer.setEventHandler { [self] in
            if DispatchTime.now() > lastReceived + timeout {
                fail("The other device stopped responding.", onState: onState)
            } else {
                send(ping)
            }
        }
        timer.resume()
        heartbeatTimer = timer
    }

    private func stopHeartbeat() {
        heartbeatTimer?.cancel()
        heartbeatTimer = nil
    }

    private static func dispatchInterval(_ duration: Duration) -> DispatchTimeInterval {
        let (seconds, attoseconds) = duration.components
        return .nanoseconds(Int(seconds) * 1_000_000_000 + Int(attoseconds / 1_000_000_000))
    }

    private func reject(_ reason: String, onState: @Sendable (State) -> Void) {
        guard !hasFailed else { return }
        hasFailed = true
        stopHeartbeat()
        onState(.rejected(reason))
        connection.forceCancel()
    }

    private func fail(_ reason: String, onState: @Sendable (State) -> Void) {
        guard !hasFailed else { return }
        hasFailed = true
        stopHeartbeat()
        onState(.failed(reason))
        connection.forceCancel()
    }
}

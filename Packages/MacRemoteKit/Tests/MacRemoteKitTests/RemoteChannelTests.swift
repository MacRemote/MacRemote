import CryptoKit
import Foundation
import Network
import Synchronization
import Testing

@testable import MacRemoteKit

/// A loopback server that accepts connections and records every message it receives.
private final class LoopbackServer: Sendable {
    let listener: NWListener
    let received = Mutex<[RemoteMessage]>([])
    let states = StateLog()
    private let heartbeat: RemoteChannel.Heartbeat?
    let channels = Mutex<[RemoteChannel]>([])
    private let port = Mutex<NWEndpoint.Port?>(nil)

    init(keys: [String: SymmetricKey] = ["phone": testKey], heartbeat: RemoteChannel.Heartbeat? = .standard) throws {
        self.heartbeat = heartbeat
        let parameters = RemoteService.serverParameters(keys: keys, peerToPeer: true)
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: parameters)
    }

    func start() async throws -> NWEndpoint.Port {
        listener.newConnectionHandler = { [self] connection in
            let channel = RemoteChannel(connection: connection)
            channels.withLock { $0.append(channel) }
            channel.start(
                heartbeat: heartbeat,
                onState: { [self] state in states.append(state) },
                onMessage: { [self] message in received.withLock { $0.append(message) } }
            )
        }
        listener.stateUpdateHandler = { [self] state in
            if case .ready = state { port.withLock { $0 = listener.port } }
        }
        listener.start(queue: DispatchQueue(label: "LoopbackServer"))
        guard await waitUntil({ self.port.withLock { $0 } != nil }) else {
            throw CancellationError()
        }
        return port.withLock { $0! }
    }

    func stop() {
        listener.cancel()
        for channel in channels.withLock({ $0 }) { channel.cancel() }
    }
}

/// Waits until `condition` is true or the timeout passes. Returns the last value of `condition`.
private func waitUntil(timeout: Duration = .seconds(5), _ condition: @Sendable () -> Bool) async -> Bool {
    let deadline = ContinuousClock.now + timeout
    while ContinuousClock.now < deadline {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(20))
    }
    return condition()
}

/// Records every state that a client channel reports.
private final class StateLog: Sendable {
    private let states = Mutex<[RemoteChannel.State]>([])

    func append(_ state: RemoteChannel.State) { states.withLock { $0.append(state) } }
    func contains(_ state: RemoteChannel.State) -> Bool { states.withLock { $0.contains(state) } }
    func containsRejection() -> Bool {
        states.withLock { $0.contains { if case .rejected = $0 { true } else { false } } }
    }
    func containsFailure() -> Bool {
        states.withLock { $0.contains { if case .failed = $0 { true } else { false } } }
    }
}

private let testKey = SymmetricKey(data: Data(repeating: 1, count: 32))

private func connectClient(
    to port: NWEndpoint.Port, deviceID: String = "phone", key: SymmetricKey = testKey,
    heartbeat: RemoteChannel.Heartbeat? = .standard
) -> (RemoteChannel, StateLog) {
    let connection = NWConnection(
        host: "127.0.0.1", port: port,
        using: RemoteService.clientParameters(deviceID: deviceID, key: key, peerToPeer: true))
    let channel = RemoteChannel(connection: connection)
    let states = StateLog()
    channel.start(heartbeat: heartbeat, onState: { state in states.append(state) }, onMessage: { _ in })
    return (channel, states)
}

struct RemoteChannelTests {
    @Test func deliversMessagesWithPairedKey() async throws {
        let server = try LoopbackServer()
        defer { server.stop() }
        let port = try await server.start()
        let (client, states) = connectClient(to: port)
        defer { client.cancel() }

        #expect(await waitUntil { states.contains(.ready) })
        client.send(.hello(protocolVersion: 4, deviceID: "phone", deviceName: "Test", proof: Data()))
        client.send(.command(id: 1, .slide(.next)))

        #expect(await waitUntil { server.received.withLock { $0.count >= 2 } })
        #expect(
            server.received.withLock { $0 } == [
                .hello(protocolVersion: 4, deviceID: "phone", deviceName: "Test", proof: Data()),
                .command(id: 1, .slide(.next)),
            ]
        )
    }

    /// The session uses a PSK suite with an ephemeral key exchange: a key that leaks later does not open a
    /// recorded session.
    @Test func sessionHasForwardSecrecy() async throws {
        let server = try LoopbackServer()
        defer { server.stop() }
        let port = try await server.start()
        let (client, states) = connectClient(to: port)
        defer { client.cancel() }

        #expect(await waitUntil { states.contains(.ready) })
        #expect(client.tlsCipherSuite == 0xCCAC)
    }

    /// Both sides get the same session secret, so that the hello can prove which pairing key the iPhone has.
    @Test func sessionSecretMatchesOnBothSides() async throws {
        let server = try LoopbackServer()
        defer { server.stop() }
        let port = try await server.start()
        let (client, states) = connectClient(to: port)
        defer { client.cancel() }

        #expect(await waitUntil { states.contains(.ready) })
        #expect(await waitUntil { server.channels.withLock { $0.first?.sessionSecret } != nil })
        let secret = try #require(client.sessionSecret)
        #expect(secret.count == 32)
        #expect(server.channels.withLock { $0.first?.sessionSecret } == secret)
    }

    @Test func loopbackIsNotPeerToPeer() async throws {
        let server = try LoopbackServer()
        defer { server.stop() }
        let port = try await server.start()
        let (client, states) = connectClient(to: port)
        defer { client.cancel() }

        #expect(await waitUntil { states.contains(.ready) })
        #expect(!client.usesPeerToPeer)
        #expect(client.remoteHost == "127.0.0.1")
    }

    @Test func wrongKeyNeverDelivers() async throws {
        let server = try LoopbackServer()
        defer { server.stop() }
        let port = try await server.start()
        let (client, states) = connectClient(to: port, key: SymmetricKey(data: Data(repeating: 2, count: 32)))
        defer { client.cancel() }

        client.send(.command(id: 2, .click(.left)))
        // Usually the TLS alert arrives (a refusal). A TCP reset can come first: then the attempt fails.
        #expect(await waitUntil(timeout: .seconds(3)) { states.containsRejection() || states.containsFailure() })

        #expect(server.received.withLock { $0.isEmpty })
        #expect(!states.contains(.ready))
    }

    private let fastHeartbeat = RemoteChannel.Heartbeat(interval: .milliseconds(100), timeout: .milliseconds(600))

    @Test func silentPeerTimesOut() async throws {
        let server = try LoopbackServer(heartbeat: fastHeartbeat)
        defer { server.stop() }
        let port = try await server.start()
        let (client, states) = connectClient(to: port, heartbeat: nil)
        defer { client.cancel() }

        #expect(await waitUntil { states.contains(.ready) })
        #expect(await waitUntil(timeout: .seconds(3)) { server.states.containsFailure() })
    }

    @Test func heartbeatKeepsIdleChannelAlive() async throws {
        let server = try LoopbackServer(heartbeat: fastHeartbeat)
        defer { server.stop() }
        let port = try await server.start()
        let (client, states) = connectClient(to: port, heartbeat: fastHeartbeat)
        defer { client.cancel() }

        #expect(await waitUntil { states.contains(.ready) })
        _ = await waitUntil(timeout: .milliseconds(1500)) { false }
        #expect(!server.states.containsFailure())
        #expect(!states.containsFailure())
        #expect(server.received.withLock { $0.isEmpty })
    }

    @Test func twoPairedDevicesConnect() async throws {
        let keyA = SymmetricKey(data: Data(repeating: 0xA, count: 32))
        let keyB = SymmetricKey(data: Data(repeating: 0xB, count: 32))
        let server = try LoopbackServer(keys: ["A": keyA, "B": keyB])
        defer { server.stop() }
        let port = try await server.start()

        let (clientA, statesA) = connectClient(to: port, deviceID: "A", key: keyA)
        let (clientB, statesB) = connectClient(to: port, deviceID: "B", key: keyB)
        let (impostor, impostorStates) = connectClient(to: port, deviceID: "B", key: keyA)
        defer {
            clientA.cancel()
            clientB.cancel()
            impostor.cancel()
        }

        #expect(await waitUntil { statesA.contains(.ready) && statesB.contains(.ready) })
        clientA.send(.command(id: 1, .slide(.next)))
        clientB.send(.command(id: 1, .slide(.previous)))
        impostor.send(.command(id: 2, .click(.left)))
        #expect(await waitUntil { server.received.withLock { $0.count >= 2 } })
        _ = await waitUntil(timeout: .seconds(1)) { false }
        #expect(
            Set(server.received.withLock { $0.map { "\($0)" } })
                == Set(
                    [RemoteMessage.command(id: 1, .slide(.next)), .command(id: 1, .slide(.previous))].map { "\($0)" }))
        #expect(!impostorStates.contains(.ready))
    }

    @Test func serverWithoutKeysAcceptsNothing() async throws {
        let server = try LoopbackServer(keys: [:])
        defer { server.stop() }
        let port = try await server.start()
        let (client, states) = connectClient(to: port)
        defer { client.cancel() }
        client.send(.command(id: 1, .slide(.next)))
        _ = await waitUntil(timeout: .seconds(2)) { false }
        #expect(!states.contains(.ready))
        #expect(server.received.withLock { $0.isEmpty })
    }
}

/// How the channel reads a connection wait or failure.
struct ChannelErrorTests {
    /// A reset before the session is ready ends the attempt, but it is not a refused key: the Mac also resets the
    /// connections in its accept queue when it restarts its listener. Before, the client stayed in `.connecting`
    /// (`wrongKeyNeverDelivers` failed once).
    @Test func resetBeforeReadyIsAFailure() {
        let state = RemoteChannel.state(waitingWith: .posix(.ECONNRESET), isReady: false)
        guard case .failed = state else {
            Issue.record("Expected a failure, got \(String(describing: state))")
            return
        }
    }

    @Test func tlsErrorBeforeReadyIsARejection() {
        guard case .rejected = RemoteChannel.state(waitingWith: .tls(-9806), isReady: false) else {
            Issue.record("Expected a rejection")
            return
        }
    }

    /// No network yet: the connection waits and tries again.
    @Test func networkDownBeforeReadyKeepsConnecting() {
        #expect(RemoteChannel.state(waitingWith: .posix(.ENETDOWN), isReady: false) == .connecting)
    }

    @Test func waitAfterReadyIsAFailure() {
        guard case .failed = RemoteChannel.state(waitingWith: .posix(.ECONNRESET), isReady: true) else {
            Issue.record("Expected a failure")
            return
        }
    }
}

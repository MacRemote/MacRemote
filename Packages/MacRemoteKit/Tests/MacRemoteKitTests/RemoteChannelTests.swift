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
    private let channels = Mutex<[RemoteChannel]>([])
    private let port = Mutex<NWEndpoint.Port?>(nil)

    init(passcode: String, heartbeat: RemoteChannel.Heartbeat? = .standard) throws {
        self.heartbeat = heartbeat
        let parameters = RemoteService.parameters(passcode: passcode)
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
    func containsFailure() -> Bool {
        states.withLock { $0.contains { if case .failed = $0 { true } else { false } } }
    }
}

private func connectClient(
    to port: NWEndpoint.Port, passcode: String, heartbeat: RemoteChannel.Heartbeat? = .standard
) -> (RemoteChannel, StateLog) {
    let connection = NWConnection(host: "127.0.0.1", port: port, using: RemoteService.parameters(passcode: passcode))
    let channel = RemoteChannel(connection: connection)
    let states = StateLog()
    channel.start(heartbeat: heartbeat, onState: { state in states.append(state) }, onMessage: { _ in })
    return (channel, states)
}

struct RemoteChannelTests {
    @Test func passcodeIsSixDigits() {
        for _ in 0..<100 {
            let passcode = RemoteService.makePasscode()
            #expect(passcode.count == 6)
            #expect(passcode.allSatisfy { $0.isASCII && $0.isNumber })
        }
    }

    @Test func deliversMessagesWithSamePasscode() async throws {
        let server = try LoopbackServer(passcode: "123456")
        defer { server.stop() }
        let port = try await server.start()
        let (client, states) = connectClient(to: port, passcode: "123456")
        defer { client.cancel() }

        #expect(await waitUntil { states.contains(.ready) })
        client.send(.hello(protocolVersion: 1, deviceName: "Test"))
        client.send(.slide(.next))

        #expect(await waitUntil { server.received.withLock { $0.count >= 2 } })
        #expect(
            server.received.withLock { $0 } == [.hello(protocolVersion: 1, deviceName: "Test"), .slide(.next)]
        )
    }

    @Test func wrongPasscodeNeverDelivers() async throws {
        let server = try LoopbackServer(passcode: "123456")
        defer { server.stop() }
        let port = try await server.start()
        let (client, states) = connectClient(to: port, passcode: "654321")
        defer { client.cancel() }

        client.send(.click(.left))
        _ = await waitUntil(timeout: .seconds(3)) { false }

        #expect(server.received.withLock { $0.isEmpty })
        #expect(!states.contains(.ready))
    }

    private let fastHeartbeat = RemoteChannel.Heartbeat(interval: .milliseconds(100), timeout: .milliseconds(600))

    @Test func silentPeerTimesOut() async throws {
        let server = try LoopbackServer(passcode: "123456", heartbeat: fastHeartbeat)
        defer { server.stop() }
        let port = try await server.start()
        let (client, states) = connectClient(to: port, passcode: "123456", heartbeat: nil)
        defer { client.cancel() }

        #expect(await waitUntil { states.contains(.ready) })
        #expect(await waitUntil(timeout: .seconds(3)) { server.states.containsFailure() })
    }

    @Test func heartbeatKeepsIdleChannelAlive() async throws {
        let server = try LoopbackServer(passcode: "123456", heartbeat: fastHeartbeat)
        defer { server.stop() }
        let port = try await server.start()
        let (client, states) = connectClient(to: port, passcode: "123456", heartbeat: fastHeartbeat)
        defer { client.cancel() }

        #expect(await waitUntil { states.contains(.ready) })
        _ = await waitUntil(timeout: .milliseconds(1500)) { false }
        #expect(!server.states.containsFailure())
        #expect(!states.containsFailure())
        #expect(server.received.withLock { $0.isEmpty })
    }
}

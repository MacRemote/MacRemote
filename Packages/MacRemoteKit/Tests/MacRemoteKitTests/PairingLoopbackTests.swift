import CryptoKit
import Foundation
import Network
import Synchronization
import Testing

@testable import MacRemoteKit

private func waitFor(_ condition: @Sendable () -> Bool) async -> Bool {
    let deadline = ContinuousClock.now + .seconds(5)
    while ContinuousClock.now < deadline {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(20))
    }
    return condition()
}

/// Pairs over a real TCP connection, then opens a TLS session with the new key.
@Test func pairThenConnectOverLoopback() async throws {
    let queue = DispatchQueue(label: "PairingLoopback")
    let macResult = Mutex<PairingResult?>(nil)
    let phoneResult = Mutex<PairingResult?>(nil)
    let channels = Mutex<[FramedChannel<PairingMessage>]>([])

    // The Mac: a responder that allows the first request.
    let pairingParameters = RemoteService.pairingParameters(peerToPeer: true)
    pairingParameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
    let pairingListener = try NWListener(using: pairingParameters)
    let responder = Mutex(PairingResponder(macID: "mac", macName: "Test Mac"))
    pairingListener.newConnectionHandler = { connection in
        let channel = FramedChannel<PairingMessage>(connection: connection)
        channels.withLock { $0.append(channel) }
        channel.start(
            heartbeat: nil, onState: { _ in },
            onMessage: { message in
                responder.withLock { responder in
                    switch try? responder.receive(message) {
                    case .send(let reply):
                        channel.send(reply)
                    case .awaitingDecision:
                        if let reply = try? responder.decide(allow: true) { channel.send(reply) }
                    case .paired(let result):
                        macResult.withLock { $0 = result }
                    case nil:
                        break
                    }
                }
            })
    }
    let pairingPort = Mutex<NWEndpoint.Port?>(nil)
    pairingListener.stateUpdateHandler = { state in
        if case .ready = state { pairingPort.withLock { $0 = pairingListener.port } }
    }
    pairingListener.start(queue: queue)
    defer { pairingListener.cancel() }
    #expect(await waitFor { pairingPort.withLock { $0 } != nil })

    // The iPhone: an initiator.
    let initiator = Mutex(PairingInitiator(deviceID: "6B29FC40-CA47-1067-B31D-00DD010662DA", deviceName: "Test iPhone"))
    let phoneChannel = FramedChannel<PairingMessage>(
        connection: NWConnection(
            host: "127.0.0.1", port: pairingPort.withLock { $0! },
            using: RemoteService.pairingParameters(peerToPeer: true)))
    let request = initiator.withLock { $0.start() }
    phoneChannel.start(
        heartbeat: nil,
        onState: { state in if state == .ready { phoneChannel.send(request) } },
        onMessage: { message in
            initiator.withLock { initiator in
                switch try? initiator.receive(message) {
                case .send(let reply, _): phoneChannel.send(reply)
                case .paired(let result, let confirm):
                    phoneResult.withLock { $0 = result }
                    phoneChannel.send(confirm)
                case nil: break
                }
            }
        })
    defer { phoneChannel.cancel() }

    #expect(await waitFor { phoneResult.withLock { $0 } != nil && macResult.withLock { $0 } != nil })
    let mac = try #require(macResult.withLock { $0 })
    let phone = try #require(phoneResult.withLock { $0 })
    #expect(mac.code == phone.code)

    // The session with the new key.
    let sessionParameters = RemoteService.serverParameters(keys: [mac.peerID: mac.key], peerToPeer: true)
    sessionParameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
    let sessionListener = try NWListener(using: sessionParameters)
    let received = Mutex<[RemoteMessage]>([])
    let sessions = Mutex<[RemoteChannel]>([])
    sessionListener.newConnectionHandler = { connection in
        let channel = RemoteChannel(connection: connection)
        sessions.withLock { $0.append(channel) }
        channel.start(onState: { _ in }, onMessage: { message in received.withLock { $0.append(message) } })
    }
    let sessionPort = Mutex<NWEndpoint.Port?>(nil)
    sessionListener.stateUpdateHandler = { state in
        if case .ready = state { sessionPort.withLock { $0 = sessionListener.port } }
    }
    sessionListener.start(queue: queue)
    defer {
        sessionListener.cancel()
        for channel in sessions.withLock({ $0 }) { channel.cancel() }
    }
    #expect(await waitFor { sessionPort.withLock { $0 } != nil })

    let client = RemoteChannel(
        connection: NWConnection(
            host: "127.0.0.1", port: sessionPort.withLock { $0! },
            using: RemoteService.clientParameters(
                deviceID: "6B29FC40-CA47-1067-B31D-00DD010662DA", key: phone.key, peerToPeer: true)))
    client.start(
        onState: { state in if state == .ready { client.send(.command(id: 1, .slide(.next))) } }, onMessage: { _ in })
    defer { client.cancel() }
    #expect(await waitFor { received.withLock { $0 } == [.command(id: 1, .slide(.next))] })
}

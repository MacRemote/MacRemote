import MacRemoteKit
import Network
import Observation
import UIKit

/// The connection from the iPhone to one Mac.
@MainActor @Observable final class RemoteClient {
    enum Status: Equatable {
        case idle
        case connecting
        case connected
        case failed(String)
    }

    private static let connectTimeout: Duration = .seconds(10)

    private(set) var status: Status = .idle
    private var channel: RemoteChannel?
    private var timeoutTask: Task<Void, Never>?

    /// Connects to `endpoint`. The passcode must be the one that the Mac shows.
    func connect(to endpoint: NWEndpoint, passcode: String) {
        disconnect()
        let channel = RemoteChannel(
            connection: NWConnection(to: endpoint, using: RemoteService.parameters(passcode: passcode)))
        self.channel = channel
        status = .connecting
        channel.start(
            onState: { [weak self, weak channel] state in
                onMain {
                    guard let self, let channel else { return }
                    self.channelChanged(channel, to: state)
                }
            },
            onMessage: { _ in }
        )
        timeoutTask = Task { [weak self] in
            try? await Task.sleep(for: Self.connectTimeout)
            guard !Task.isCancelled, let self, self.status == .connecting else { return }
            self.end(with: .failed("Could not connect. Check the passcode and the network."))
        }
    }

    /// Sends a message. The client drops the message when it is not connected.
    func send(_ message: RemoteMessage) {
        guard status == .connected else { return }
        channel?.send(message)
    }

    func disconnect() {
        end(with: .idle)
    }

    private func end(with newStatus: Status) {
        timeoutTask?.cancel()
        timeoutTask = nil
        let old = channel
        channel = nil
        old?.cancel()
        status = newStatus
    }

    private func channelChanged(_ changed: RemoteChannel, to state: RemoteChannel.State) {
        guard changed === channel else { return }
        switch state {
        case .connecting:
            break
        case .ready:
            timeoutTask?.cancel()
            changed.send(.hello(protocolVersion: MacRemoteKit.protocolVersion, deviceName: UIDevice.current.name))
            status = .connected
        case .failed(let reason):
            end(with: .failed(reason))
        case .cancelled:
            end(with: .failed("The Mac closed the connection."))
        }
    }
}

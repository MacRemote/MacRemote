import CryptoKit
import MacRemoteKit
import Network
import Observation
import UIKit

/// The session from the iPhone to one paired Mac.
@MainActor @Observable final class RemoteClient {
    enum Status: Equatable {
        case idle
        case connecting
        /// The iPhone controls the Mac.
        case connected(macName: String)
        /// Another iPhone controls the Mac. This iPhone waits on standby.
        case inUse(byDeviceName: String)
        case failed(String)
        /// The Mac refused the key. It removed the pairing.
        case keyRejected
    }

    private(set) var status: Status = .idle
    /// The ID of the Mac of the current or last session.
    private(set) var macID: String?
    /// Called after each status change.
    @ObservationIgnored var onStatusChange: ((Status) -> Void)?

    private var channel: RemoteChannel?
    private var timeoutTask: Task<Void, Never>?

    var isConnected: Bool {
        if case .connected = status { return true }
        return false
    }

    /// Connects to a paired Mac with the pairing key. The attempt fails when the Mac does not answer within
    /// `timeout`.
    func connect(
        to endpoint: NWEndpoint, macID: String, deviceID: String, key: SymmetricKey, peerToPeer: Bool,
        timeout: Duration
    ) {
        end(with: nil)
        self.macID = macID
        let parameters = RemoteService.clientParameters(deviceID: deviceID, key: key, peerToPeer: peerToPeer)
        let channel = RemoteChannel(connection: NWConnection(to: endpoint, using: parameters))
        self.channel = channel
        setStatus(.connecting)
        channel.start(
            onState: { [weak self, weak channel] state in
                onMain {
                    guard let self, let channel, channel === self.channel else { return }
                    self.channelChanged(channel, to: state, deviceID: deviceID)
                }
            },
            onMessage: { [weak self, weak channel] message in
                onMain {
                    guard let self, let channel, channel === self.channel else { return }
                    self.handle(message)
                }
            }
        )
        timeoutTask = Task { [weak self] in
            try? await Task.sleep(for: timeout)
            guard !Task.isCancelled, let self, self.status == .connecting else { return }
            self.end(with: .failed("Could not connect to the Mac."))
        }
    }

    /// Sends a message. The client drops the message when it does not control the Mac.
    func send(_ message: RemoteMessage) {
        guard isConnected else { return }
        channel?.send(message)
    }

    func disconnect() {
        end(with: .idle)
    }

    private func end(with newStatus: Status?) {
        timeoutTask?.cancel()
        timeoutTask = nil
        let old = channel
        channel = nil
        old?.cancel()
        if let newStatus { setStatus(newStatus) }
    }

    private func setStatus(_ newStatus: Status) {
        status = newStatus
        onStatusChange?(newStatus)
    }

    private func channelChanged(_ changed: RemoteChannel, to state: RemoteChannel.State, deviceID: String) {
        switch state {
        case .connecting:
            break
        case .ready:
            changed.send(
                .hello(
                    protocolVersion: MacRemoteKit.protocolVersion, deviceID: deviceID,
                    deviceName: UIDevice.current.name))
        case .rejected:
            end(with: .keyRejected)
        case .failed(let reason):
            end(with: .failed(reason))
        case .cancelled:
            end(with: .failed("The Mac closed the connection."))
        }
    }

    /// Called on the main actor with the result of a command.
    @ObservationIgnored var onResult: ((UInt32, String?) -> Void)?

    private func handle(_ message: RemoteMessage) {
        switch message {
        case .welcome(let macName):
            timeoutTask?.cancel()
            setStatus(.connected(macName: macName))
        case .inUse(let name):
            timeoutTask?.cancel()
            setStatus(.inUse(byDeviceName: name))
        case .released:
            setStatus(.inUse(byDeviceName: "another iPhone"))
        case .result(let id, let failure):
            onResult?(id, failure)
        case .motionSetup, .motionReady:
            // The motion link comes in the next change.
            break
        case .hello, .motion, .ping, .mode, .command, .tool, .resize, .button, .scroll:
            break
        }
    }
}

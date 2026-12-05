import MacRemoteKit
import Network
import Observation

/// Runs the iPhone side of a pairing with one Mac.
@MainActor @Observable final class PairingClient {
    enum State: Equatable {
        case idle
        /// The Mac is not in pairing mode. The user must open Pair New iPhone on the Mac.
        case waitingForMac
        case connecting
        /// The user compares this code with the Mac and clicks Allow there.
        case showingCode(String)
        case paired(macName: String)
        case failed(String)
    }

    private static let timeout: Duration = .seconds(90)

    private(set) var state = State.idle
    /// Called after a successful pairing, before the state changes to `paired`.
    @ObservationIgnored var onPaired: ((PairingRecord) -> Void)?

    private var channel: FramedChannel<PairingMessage>?
    private var initiator: PairingInitiator?
    private var timeoutTask: Task<Void, Never>?

    func wait() {
        cancel()
        state = .waitingForMac
    }

    func start(endpoint: NWEndpoint, macID: String, deviceID: String, deviceName: String, peerToPeer: Bool) {
        cancel()
        state = .connecting
        let channel = FramedChannel<PairingMessage>(
            connection: NWConnection(to: endpoint, using: RemoteService.pairingParameters(peerToPeer: peerToPeer)))
        var initiator = PairingInitiator(deviceID: deviceID, deviceName: deviceName, expectedMacID: macID)
        let request = initiator.start()
        self.initiator = initiator
        self.channel = channel
        channel.start(
            heartbeat: nil,
            onState: { [weak self, weak channel] state in
                onMain {
                    guard let self, let channel, channel === self.channel else { return }
                    switch state {
                    case .ready: channel.send(request)
                    case .failed, .rejected, .cancelled: self.fail("The connection to the Mac closed.")
                    case .connecting: break
                    }
                }
            },
            onMessage: { [weak self, weak channel] message in
                onMain {
                    guard let self, let channel, channel === self.channel else { return }
                    self.handle(message)
                }
            })
        timeoutTask = Task { [weak self] in
            try? await Task.sleep(for: Self.timeout)
            guard !Task.isCancelled else { return }
            self?.fail("The pairing timed out. Try again.")
        }
    }

    func cancel() {
        timeoutTask?.cancel()
        timeoutTask = nil
        channel?.cancel()
        channel = nil
        initiator = nil
        state = .idle
    }

    private func handle(_ message: PairingMessage) {
        guard var initiator else { return }
        do {
            let step = try initiator.receive(message)
            self.initiator = initiator
            switch step {
            case .send(let reply, let code):
                channel?.send(reply)
                state = .showingCode(PairingCrypto.formatCode(code))
            case .paired(let result):
                // Store the key only now, after the Mac's confirmation passed the check.
                let record = PairingRecord(result)
                finish()
                onPaired?(record)
                state = .paired(macName: result.peerName)
            }
        } catch .denied {
            fail("The Mac did not allow the pairing.")
        } catch {
            fail("The pairing failed. Try again.")
        }
    }

    private func fail(_ reason: String) {
        finish()
        state = .failed(reason)
    }

    private func finish() {
        timeoutTask?.cancel()
        timeoutTask = nil
        channel?.cancel()
        channel = nil
        initiator = nil
    }
}

import Foundation
import MacRemoteKit
import Network
import Observation

/// Runs the pairing service while the pairing window is open, and drives one pairing at a time.
@MainActor @Observable final class PairingService {
    enum State: Equatable {
        /// The window is closed. The service does not run.
        case idle
        /// The service runs and waits for an iPhone. `note` tells what happened to the last attempt.
        case waiting(note: String?)
        /// An iPhone asks to pair. The user must compare the code and decide.
        case request(deviceName: String, code: String)
        /// The user allowed the pairing. The Mac waits for the iPhone to confirm that it stored the key.
        case confirming(deviceName: String)
        /// The pairing is complete.
        case paired(deviceName: String)
    }

    private(set) var state = State.idle
    /// Called on the main actor after the user allowed a pairing and the iPhone confirmed it. Returns `false` when
    /// the Mac cannot store the pairing.
    var onPaired: ((PairingRecord) -> Bool)?
    /// Called on the main actor after the user allowed a pairing, before the iPhone confirms it.
    var onAllowed: ((PairingRecord) -> Void)?
    /// Called on the main actor with the device ID when the iPhone sent a wrong confirmation: the Mac must not
    /// accept the allowed key any longer.
    var onRefused: ((String) -> Void)?

    private let macID: String
    private let macName: String
    private var listener: NWListener?
    private var channel: FramedChannel<PairingMessage>?
    private var responder: PairingResponder?
    private var timeoutTask: Task<Void, Never>?

    init(macID: String, macName: String) {
        self.macID = macID
        self.macName = macName
    }

    /// Starts the pairing service.
    func open() {
        guard listener == nil else { return }
        state = .waiting(note: nil)
        do {
            let listener = try NWListener(using: RemoteService.pairingParameters(peerToPeer: PeerToPeerSetting.isOn))
            listener.service = NWListener.Service(
                type: RemoteService.pairingBonjourType, txtRecord: RemoteService.txtRecord(macID: macID))
            listener.newConnectionHandler = { [weak self] connection in
                Self.onMain { self?.accept(connection) }
            }
            listener.stateUpdateHandler = { [weak self, weak listener] state in
                Self.onMain {
                    guard let self, let listener, listener === self.listener else { return }
                    if case .failed(let error) = state {
                        self.listener = nil
                        self.state = .waiting(note: "Pairing cannot start: \(error.localizedDescription)")
                    }
                }
            }
            listener.start(queue: .main)
            self.listener = listener
        } catch {
            state = .waiting(note: "Cannot start pairing: \(error.localizedDescription)")
        }
    }

    /// Stops the pairing service and ends an open pairing.
    func close() {
        listener?.cancel()
        listener = nil
        endPairing()
        state = .idle
    }

    /// Applies the user's decision for the open request.
    func decide(allow: Bool) {
        guard case .request(let deviceName, _) = state, var responder else { return }
        do {
            let reply = try responder.decide(allow: allow)
            self.responder = responder
            if allow {
                if let result = responder.allowedResult { onAllowed?(PairingRecord(result)) }
                channel?.send(reply)
                state = .confirming(deviceName: deviceName)
                startTimeout(PairingTimeout.step)
            } else {
                sendFinal(reply)
                state = .waiting(note: "You did not allow \(deviceName).")
            }
        } catch {
            fail("The pairing stopped.")
        }
    }

    private nonisolated static func onMain(_ work: @escaping @MainActor @Sendable () -> Void) {
        DispatchQueue.main.async { MainActor.assumeIsolated(work) }
    }

    private func accept(_ connection: NWConnection) {
        let incoming = FramedChannel<PairingMessage>(connection: connection)
        guard channel == nil, case .waiting = state else {
            // One pairing at a time.
            incoming.start(heartbeat: nil, onState: { _ in }, onMessage: { _ in })
            incoming.send(.busy)
            Task {
                try? await Task.sleep(for: .seconds(1))
                incoming.cancel()
            }
            return
        }
        channel = incoming
        responder = PairingResponder(macID: macID, macName: macName)
        incoming.start(
            heartbeat: nil,
            onState: { [weak self, weak incoming] state in
                Self.onMain {
                    guard let self, let incoming, incoming === self.channel else { return }
                    switch state {
                    case .failed, .rejected, .cancelled:
                        if case .confirming = self.state {
                            self.fail(
                                "The iPhone did not confirm. If it connects in the next minute, the pairing is complete."
                            )
                        } else {
                            self.fail("The iPhone closed the connection.")
                        }
                    case .connecting, .ready: break
                    }
                }
            },
            onMessage: { [weak self, weak incoming] message in
                Self.onMain {
                    guard let self, let incoming, incoming === self.channel else { return }
                    self.handle(message)
                }
            })
        startTimeout(PairingTimeout.step)
    }

    private func handle(_ message: PairingMessage) {
        guard var responder else { return }
        do {
            let step = try responder.receive(message)
            self.responder = responder
            switch step {
            case .send(let reply):
                channel?.send(reply)
                startTimeout(PairingTimeout.step)
            case .awaitingDecision(let deviceName, let code):
                state = .request(deviceName: deviceName, code: PairingCrypto.formatCode(code))
                startTimeout(PairingTimeout.decision)
            case .paired(let result):
                endPairing()
                if onPaired?(PairingRecord(result)) == true {
                    state = .paired(deviceName: result.peerName)
                } else {
                    state = .waiting(note: "The Mac cannot save the pairing. Try again on the iPhone.")
                }
            }
        } catch {
            // A wrong confirmation: the allowed key must not open a session later.
            if case .confirming = state, let result = responder.allowedResult {
                onRefused?(PairingRecord(result).id)
            }
            fail("The pairing failed. Try again on the iPhone.")
        }
    }

    private func startTimeout(_ duration: Duration) {
        timeoutTask?.cancel()
        timeoutTask = Task { [weak self] in
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled else { return }
            self?.timedOut()
        }
    }

    private func timedOut() {
        if case .request = state {
            // The user did not decide in time: refuse, and wait for a new request.
            sendFinal(.denied)
            state = .waiting(note: "The pairing timed out.")
        } else if case .confirming = state {
            // The iPhone can have stored the key and lost only its confirmation: its first session in the next
            // minute completes the pairing (PendingPairings).
            fail("The iPhone did not confirm. If it connects in the next minute, the pairing is complete.")
        } else {
            fail("The pairing timed out.")
        }
    }

    private func fail(_ note: String) {
        guard channel != nil else { return }
        endPairing()
        if listener != nil { state = .waiting(note: note) }
    }

    /// Sends a last message, then closes the connection after a short time, so the message can leave.
    private func sendFinal(_ message: PairingMessage) {
        guard let channel else { return }
        channel.send(message)
        self.channel = nil
        responder = nil
        timeoutTask?.cancel()
        Task {
            try? await Task.sleep(for: .seconds(1))
            channel.cancel()
        }
    }

    private func endPairing() {
        timeoutTask?.cancel()
        timeoutTask = nil
        channel?.cancel()
        channel = nil
        responder = nil
    }
}

import Foundation
import MacRemoteKit
import Network

/// Receives the motion packets of one session over UDP.
///
/// The listener uses a random port. The Mac sends the port to the phone over TLS. Each packet must open with the
/// session's ``MotionSession``; other packets are dropped.
@MainActor final class MotionLink {
    /// Packets from more senders than this close the oldest sender. The phone uses one.
    private static let maxSenders = 4

    private let session: MotionSession
    private let listener: NWListener?
    private let queue = DispatchQueue(label: "MacRemote.MotionLink")
    private let onSample: (MotionSample) -> Void
    private var senders: [NWConnection] = []
    private var isStopped = false
    /// True after `onReady` ran. The setup goes to the phone once: a second setup with the same key would restart
    /// the phone's hold IDs, and the nonces would repeat.
    private var reported = false

    init(session: MotionSession, peerToPeer: Bool, onSample: @escaping (MotionSample) -> Void) {
        self.session = session
        self.onSample = onSample
        listener = try? NWListener(using: RemoteService.motionParameters(peerToPeer: peerToPeer))
    }

    /// Starts the listener. `onReady` runs once: with the UDP port when the listener is ready, or with `nil` when
    /// the listener cannot start.
    func start(onReady: @escaping @MainActor (UInt16?) -> Void) {
        let report: @MainActor (UInt16?) -> Void = { [weak self] port in
            guard let self, !self.isStopped, !self.reported else { return }
            self.reported = true
            onReady(port)
        }
        guard let listener else {
            report(nil)
            return
        }
        let session = session
        let queue = queue
        listener.stateUpdateHandler = { [weak listener] state in
            switch state {
            case .ready:
                let port = listener?.port?.rawValue
                Self.onMain { report(port) }
            case .failed:
                Self.onMain { report(nil) }
            default:
                break
            }
        }
        listener.newConnectionHandler = { [weak self] connection in
            let deliver: @Sendable (MotionSample) -> Void = { sample in
                Self.onMain { self?.deliver(sample) }
            }
            connection.start(queue: queue)
            Self.receive(on: connection, session: session, deliver: deliver)
            Self.onMain {
                guard let self, !self.isStopped else {
                    connection.cancel()
                    return
                }
                self.senders.append(connection)
                if self.senders.count > Self.maxSenders { self.senders.removeFirst().cancel() }
            }
        }
        listener.start(queue: queue)
    }

    func stop() {
        isStopped = true
        listener?.cancel()
        for sender in senders { sender.cancel() }
        senders = []
    }

    private func deliver(_ sample: MotionSample) {
        guard !isStopped else { return }
        onSample(sample)
    }

    private nonisolated static func receive(
        on connection: NWConnection, session: MotionSession, deliver: @escaping @Sendable (MotionSample) -> Void
    ) {
        connection.receiveMessage { data, _, _, error in
            if let data, let sample = session.open(data) { deliver(sample) }
            if error == nil { receive(on: connection, session: session, deliver: deliver) }
        }
    }

    private nonisolated static func onMain(_ work: @escaping @MainActor @Sendable () -> Void) {
        DispatchQueue.main.async { MainActor.assumeIsolated(work) }
    }
}

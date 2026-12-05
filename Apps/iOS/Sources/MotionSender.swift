import Foundation
import MacRemoteKit
import Network

/// Sends the sealed motion packets of one session to the Mac over UDP and over Bluetooth LE. The Mac applies the
/// copy that arrives first, so a Wi-Fi stall does not stop the pointer.
///
/// If the Mac does not confirm UDP within ``MotionFallback/limit`` of the first hold, and does not confirm Bluetooth
/// either, each packet also goes over the TLS session. UDP continues, so that the Mac can confirm it later. Without a UDP port (the Mac could not
/// open UDP), all packets go over the TLS session.
@MainActor final class MotionSender {
    private let session: MotionSession
    private let connection: NWConnection?
    private let bluetooth: BluetoothMotionPeripheral
    private var totals = MotionTotals()
    private var fallback = MotionFallback()

    /// The session token. One sender serves one session token.
    var token: Data { session.token }

    init(session: MotionSession, host: NWEndpoint.Host, port: NWEndpoint.Port?, peerToPeer: Bool) {
        self.session = session
        connection = port.map {
            NWConnection(host: host, port: $0, using: RemoteService.motionParameters(peerToPeer: peerToPeer))
        }
        connection?.start(queue: DispatchQueue(label: "MacRemote.MotionSender"))
        bluetooth = BluetoothMotionPeripheral(name: session.bluetoothName)
    }

    /// Starts a new hold. Hold IDs count from 1 in each session, and each session has its own key.
    func holdStarted() {
        totals.beginHold()
        fallback.holdStarted(at: ProcessInfo.processInfo.systemUptime)
    }

    /// The Mac confirmed a UDP packet.
    func ready() {
        fallback.ready()
    }

    /// The Mac confirmed a Bluetooth packet.
    func bluetoothReady() {
        bluetooth.confirm()
    }

    /// Sends one movement. `overTLS` sends the packet over the TLS session while the fallback is on.
    func send(_ delta: PointerDelta, overTLS: (Data) -> Void) {
        let packet = session.seal(totals.add(delta))
        bluetooth.send(packet)
        guard let connection else {
            overTLS(packet)
            return
        }
        connection.send(content: packet, completion: .idempotent)
        let now = ProcessInfo.processInfo.systemUptime
        if fallback.usesFallback(at: now, bluetoothReady: bluetooth.isReady) { overTLS(packet) }
    }

    func stop() {
        connection?.cancel()
        bluetooth.stop()
    }
}

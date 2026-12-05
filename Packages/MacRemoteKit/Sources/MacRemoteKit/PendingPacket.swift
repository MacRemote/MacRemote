import Foundation

/// Keeps the newest motion packet that a full Bluetooth send queue refused, and sends it when the queue has room.
///
/// Each packet carries the totals of its hold, so only the newest packet matters: a newer packet replaces the kept
/// one. This makes sure that the last packet of a hold arrives.
public struct PendingPacket: Sendable {
    private var packet: Data?

    public init() {}

    /// Sends `packet` with `send`. When `send` returns `false` (the queue is full), keeps the packet for ``retry(_:)``.
    public mutating func send(_ packet: Data, with send: (Data) -> Bool) {
        self.packet = send(packet) ? nil : packet
    }

    /// The queue has room again: sends the kept packet, if any.
    public mutating func retry(with send: (Data) -> Bool) {
        guard let packet else { return }
        if send(packet) { self.packet = nil }
    }

    public mutating func clear() {
        packet = nil
    }
}

import Foundation

/// Decides when the phone sends motion over the TLS session instead of UDP.
///
/// UDP can be blocked between the devices. If the Mac does not confirm a UDP packet within ``limit`` of the
/// first hold, and Bluetooth does not carry motion either, motion goes over the TLS session. A remote that does
/// not move is worse than a remote that stalls.
/// Make a new value for each session.
public struct MotionFallback: Sendable {
    /// The time that the Mac has to confirm UDP after the first hold.
    public static let limit: TimeInterval = 2

    private var firstHold: TimeInterval?
    private var isReady = false

    public init() {}

    public mutating func holdStarted(at time: TimeInterval) {
        if firstHold == nil { firstHold = time }
    }

    /// The Mac confirmed a UDP packet.
    public mutating func ready() {
        isReady = true
    }

    /// - Parameter bluetoothReady: Whether a Mac subscribed to the Bluetooth motion link.
    public func usesFallback(at time: TimeInterval, bluetoothReady: Bool) -> Bool {
        guard !isReady, !bluetoothReady, let firstHold else { return false }
        return time - firstHold >= Self.limit
    }
}

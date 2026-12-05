import Foundation

/// The links that carry motion, for the Mac panel: the links that carried the last hold.
///
/// The phone sends only during a hold, so the links stay on the panel between holds. A link counts when it carried
/// the hold in the last ``window`` before the newest packet of the hold. The value changes only when a packet
/// comes, so the panel needs no timer.
public struct MotionLinkStatus: Sendable {
    public enum Link: Hashable, Sendable {
        case udp
        case bluetooth
        /// The TLS session, as the last resort.
        case tcp
    }

    public static let window: TimeInterval = 1

    private var hold: UInt32 = 0
    private var lastPacket: [Link: TimeInterval] = [:]

    public init() {}

    public mutating func received(via link: Link, hold: UInt32, at time: TimeInterval) {
        guard hold >= self.hold else { return }
        if hold > self.hold {
            self.hold = hold
            lastPacket = [:]
        }
        lastPacket[link] = max(lastPacket[link] ?? time, time)
    }

    public var links: Set<Link> {
        guard let newest = lastPacket.values.max() else { return [] }
        return Set(lastPacket.filter { newest - $0.value <= Self.window }.keys)
    }
}

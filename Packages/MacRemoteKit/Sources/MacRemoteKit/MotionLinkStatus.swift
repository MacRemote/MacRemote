import Foundation

/// The links that carry motion now, for the Mac panel. A link counts when a valid packet came over it in the last
/// ``window``.
public struct MotionLinkStatus: Sendable {
    public enum Link: Hashable, Sendable {
        case udp
        case bluetooth
        /// The TLS session, as the last resort.
        case tcp
    }

    public static let window: TimeInterval = 2

    private var lastPacket: [Link: TimeInterval] = [:]

    public init() {}

    public mutating func received(via link: Link, at time: TimeInterval) {
        lastPacket[link] = time
    }

    public func links(at time: TimeInterval) -> Set<Link> {
        Set(lastPacket.filter { time - $0.value <= Self.window }.keys)
    }
}

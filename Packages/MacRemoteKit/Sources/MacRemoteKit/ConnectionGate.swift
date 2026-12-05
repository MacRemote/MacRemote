/// Decides which connection controls the Mac.
///
/// A new connection is pending until it sends a valid hello. One connection controls the Mac at a time.
/// A valid hello while another connection has control puts the connection on standby: it stays open,
/// but it cannot send input. When the active connection closes, the oldest standby connection gets control.
/// A pending connection that does not send a hello before the deadline expires, so a silent connection
/// cannot block the real iPhone.
public struct ConnectionGate<ID: Hashable & Sendable>: Sendable {
    /// The time that a pending connection has to send a valid hello.
    public static var helloDeadline: Duration { .seconds(5) }

    public enum HelloDecision: Equatable, Sendable {
        /// The connection now controls the Mac.
        case promote
        /// Another connection has control. This connection waits.
        case standby
        /// Close the connection.
        case reject
    }

    /// The connection that controls the Mac.
    public private(set) var active: ID?
    /// The connections that wait for control, oldest first.
    public private(set) var standby: [ID] = []
    private var pending: [ID: ContinuousClock.Instant] = [:]

    public init() {}

    /// Records a new connection.
    public mutating func opened(_ id: ID, at now: ContinuousClock.Instant) {
        pending[id] = now
    }

    /// Decides what to do with a hello.
    ///
    /// - Parameter replacing: an older connection of the same device, for example after a network drop. The new
    ///   connection takes its place (control or its standby position), and the old connection no longer counts.
    public mutating func receivedHello(from id: ID, protocolVersion: Int, replacing old: ID? = nil) -> HelloDecision {
        if id == active { return .promote }
        if standby.contains(id) { return .standby }
        guard pending.removeValue(forKey: id) != nil, protocolVersion == MacRemoteKit.protocolVersion else {
            return .reject
        }
        if let old, old != id {
            if old == active {
                active = id
                return .promote
            }
            if let index = standby.firstIndex(of: old) {
                standby[index] = id
                return .standby
            }
        }
        if active == nil {
            active = id
            return .promote
        }
        standby.append(id)
        return .standby
    }

    /// True when the connection can send input.
    public func accepts(messageFrom id: ID) -> Bool {
        id == active
    }

    /// Records a closed connection. Returns the standby connection that gets control now, if any.
    public mutating func closed(_ id: ID) -> ID? {
        pending.removeValue(forKey: id)
        standby.removeAll { $0 == id }
        guard id == active else { return nil }
        active = standby.isEmpty ? nil : standby.removeFirst()
        return active
    }

    /// Gives control to a standby connection. Returns the connection that had control, which is now on standby.
    /// Returns `nil` and changes nothing if `id` is not on standby.
    public mutating func switchTo(_ id: ID) -> ID? {
        guard let index = standby.firstIndex(of: id), let old = active else { return nil }
        standby.remove(at: index)
        standby.append(old)
        active = id
        return old
    }

    /// Returns the pending connections that passed the hello deadline. Close them.
    public func expired(at now: ContinuousClock.Instant) -> [ID] {
        pending.filter { now - $0.value > Self.helloDeadline }.map(\.key)
    }
}

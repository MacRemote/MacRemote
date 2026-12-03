/// Decides which connection controls the Mac.
///
/// A new connection is pending until it sends a valid hello. Only one connection is active at a time,
/// and only the active connection can send input. A pending connection that does not send a hello
/// before the deadline expires, so a silent connection cannot block the real iPhone.
public struct ConnectionGate<ID: Hashable & Sendable>: Sendable {
    /// The time that a pending connection has to send a valid hello.
    public static var helloDeadline: Duration { .seconds(5) }
    /// The number of failed attempts after which the passcode must change.
    public static var maxFailedAttempts: Int { 5 }

    public enum HelloDecision: Equatable, Sendable {
        /// The connection is now active.
        case promote
        /// Close the connection.
        case reject
    }

    /// The connection that controls the Mac.
    public private(set) var active: ID?
    private var pending: [ID: ContinuousClock.Instant] = [:]
    private var failedAttempts = 0

    public init() {}

    /// Records a new connection.
    public mutating func opened(_ id: ID, at now: ContinuousClock.Instant) {
        pending[id] = now
    }

    /// Decides what to do with a hello.
    public mutating func receivedHello(from id: ID, protocolVersion: Int) -> HelloDecision {
        if id == active { return .promote }
        guard pending.removeValue(forKey: id) != nil,
            protocolVersion == MacRemoteKit.protocolVersion,
            active == nil
        else { return .reject }
        active = id
        failedAttempts = 0
        return .promote
    }

    /// True when the connection can send input.
    public func accepts(messageFrom id: ID) -> Bool {
        id == active
    }

    /// Records a closed connection. Returns true when the passcode must change.
    ///
    /// A pending connection that closes before a valid hello counts as a failed attempt,
    /// for example after a wrong passcode.
    public mutating func closed(_ id: ID) -> Bool {
        if id == active {
            active = nil
            return false
        }
        guard pending.removeValue(forKey: id) != nil else { return false }
        failedAttempts += 1
        guard failedAttempts >= Self.maxFailedAttempts else { return false }
        failedAttempts = 0
        return true
    }

    /// Returns the pending connections that passed the hello deadline. Close them.
    public func expired(at now: ContinuousClock.Instant) -> [ID] {
        pending.filter { now - $0.value > Self.helloDeadline }.map(\.key)
    }
}

/// The outcome of a command that the iPhone sent.
public enum CommandOutcome: Equatable, Sendable {
    /// The Mac ran the command. `roundTrip` is the time from send to result.
    case succeeded(roundTrip: Duration)
    /// The command did not run. The text tells the user why.
    case failed(String)
}

/// Keeps the commands that wait for a result from the Mac.
///
/// A command that gets no result within the timeout fails one time. A result that arrives after the timeout also
/// fails, and a result after that has no effect.
public struct CommandTracker: Sendable {
    /// The text for a command that got no result in time.
    public static let noAnswer = "The Mac did not answer."
    /// The text for a command that was in flight when the connection dropped.
    public static let connectionLost = "The connection to the Mac dropped."
    /// The text for a command that was in flight when another iPhone took control of the Mac.
    public static let controlLost = "Another iPhone now controls the Mac."

    private let timeout: Duration
    private var nextID: UInt32
    private var waiting: [UInt32: ContinuousClock.Instant] = [:]

    public init(timeout: Duration = .seconds(1), nextID: UInt32 = 1) {
        self.timeout = timeout
        self.nextID = nextID == 0 ? 1 : nextID
    }

    /// Gives an ID to a new command. IDs start at 1, and 0 is never used.
    public mutating func issue(at time: ContinuousClock.Instant) -> UInt32 {
        let id = nextID
        nextID = nextID == UInt32.max ? 1 : nextID + 1
        waiting[id] = time
        return id
    }

    /// Applies a result. Returns `nil` for an unknown, finished or expired command.
    public mutating func resolve(
        id: UInt32, failure: String?, at time: ContinuousClock.Instant
    ) -> CommandOutcome? {
        guard let sent = waiting.removeValue(forKey: id) else { return nil }
        if let failure { return .failed(failure) }
        if time - sent > timeout { return .failed(Self.noAnswer) }
        return .succeeded(roundTrip: time - sent)
    }

    /// Fails and forgets all commands in flight, for example after the connection dropped.
    public mutating func failAll(reason: String = connectionLost) -> [CommandOutcome] {
        defer { waiting = [:] }
        return waiting.map { _ in .failed(reason) }
    }

    /// Fails and forgets each command that is older than the timeout.
    public mutating func expire(at time: ContinuousClock.Instant) -> [CommandOutcome] {
        let late = waiting.filter { time - $0.value > timeout }
        for id in late.keys { waiting[id] = nil }
        return late.map { _ in .failed(Self.noAnswer) }
    }
}

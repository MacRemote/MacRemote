/// The waiting time between reconnection attempts: 0.5, 1, 2 and 4 seconds, then 5 seconds for each attempt.
public struct ReconnectPolicy: Sendable {
    private static let first: Duration = .milliseconds(500)
    private static let maximum: Duration = .seconds(5)

    private var next = ReconnectPolicy.first

    public init() {}

    /// Returns the time to wait before the next attempt.
    public mutating func nextDelay() -> Duration {
        let delay = next
        next = min(next * 2, Self.maximum)
        return delay
    }

    /// Starts again from the shortest delay. Call it after a successful connection.
    public mutating func reset() {
        next = Self.first
    }
}

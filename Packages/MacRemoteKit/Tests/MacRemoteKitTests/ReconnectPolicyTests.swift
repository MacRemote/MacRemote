import Testing

@testable import MacRemoteKit

@Test func delaysGrowThenCap() {
    var policy = ReconnectPolicy()
    let delays = (0..<6).map { _ in policy.nextDelay() }
    #expect(delays == [.milliseconds(500), .seconds(1), .seconds(2), .seconds(4), .seconds(5), .seconds(5)])
    policy.reset()
    #expect(policy.nextDelay() == .milliseconds(500))
}

/// The Nearby screen stops after some attempts, so it counts them.
@Test func countsAttemptsUntilReset() {
    var policy = ReconnectPolicy()
    #expect(policy.attempts == 0)
    _ = policy.nextDelay()
    _ = policy.nextDelay()
    #expect(policy.attempts == 2)
    policy.reset()
    #expect(policy.attempts == 0)
}

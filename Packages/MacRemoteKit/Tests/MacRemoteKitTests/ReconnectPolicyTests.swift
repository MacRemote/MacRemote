import Testing

@testable import MacRemoteKit

@Test func delaysGrowThenCap() {
    var policy = ReconnectPolicy()
    let delays = (0..<6).map { _ in policy.nextDelay() }
    #expect(delays == [.milliseconds(500), .seconds(1), .seconds(2), .seconds(4), .seconds(5), .seconds(5)])
    policy.reset()
    #expect(policy.nextDelay() == .milliseconds(500))
}

import Testing

@testable import MacRemoteKit

@Test func oneRejectionIsNotEnough() {
    var policy = SessionRejectionPolicy()
    let first = policy.rejected(macID: "a")
    let second = policy.rejected(macID: "a")
    #expect(!first)
    #expect(second)
    #expect(policy.needsPairing(macID: "a"))
}

@Test func successClearsRejections() {
    var policy = SessionRejectionPolicy()
    _ = policy.rejected(macID: "a")
    policy.connected(macID: "a")
    let next = policy.rejected(macID: "a")
    #expect(!next)
    #expect(!policy.needsPairing(macID: "a"))
}

@Test func newPairingClearsTheMark() {
    var policy = SessionRejectionPolicy()
    _ = policy.rejected(macID: "a")
    _ = policy.rejected(macID: "a")
    policy.paired(macID: "a")
    #expect(!policy.needsPairing(macID: "a"))
}

@Test func macsAreSeparate() {
    var policy = SessionRejectionPolicy()
    _ = policy.rejected(macID: "a")
    let other = policy.rejected(macID: "b")
    #expect(!other)
}

/// Two refusals must come in a row: another failure between them (for example a reset from a listener restart)
/// starts the count again.
@Test func otherFailureBreaksTheRow() {
    var policy = SessionRejectionPolicy()
    _ = policy.rejected(macID: "a")
    policy.failed(macID: "a")
    let next = policy.rejected(macID: "a")
    #expect(!next)
}

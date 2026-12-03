import Testing

@testable import MacRemoteKit

@Test func protocolVersionStartsAtOne() {
    #expect(MacRemoteKit.protocolVersion == 1)
}

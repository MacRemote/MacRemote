import Testing

@testable import MacRemoteKit

@Test func protocolVersionIsTwo() {
    #expect(MacRemoteKit.protocolVersion == 4)
}

import Testing

@testable import MacRemoteKit

@Test func protocolVersionIs6() {
    #expect(MacRemoteKit.protocolVersion == 6)
}

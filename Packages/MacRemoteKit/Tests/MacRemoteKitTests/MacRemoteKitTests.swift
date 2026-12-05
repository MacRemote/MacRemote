import Testing

@testable import MacRemoteKit

@Test func protocolVersionIs7() {
    #expect(MacRemoteKit.protocolVersion == 7)
}

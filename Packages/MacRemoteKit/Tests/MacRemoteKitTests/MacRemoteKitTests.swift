import Testing

@testable import MacRemoteKit

@Test func protocolVersionIs5() {
    #expect(MacRemoteKit.protocolVersion == 5)
}

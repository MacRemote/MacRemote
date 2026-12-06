import Testing

@testable import MacRemoteKit

struct RemoteCommandTests {
    /// Recenter in presenter mode only moves the overlay pointer: it works without Accessibility access.
    @Test func presenterRecenterNeedsNoAccess() {
        #expect(!RemoteCommand.recenter.needsAccessibility(in: .presenter))
    }

    /// In Air Mouse mode, Recenter moves the real cursor.
    @Test func airMouseRecenterNeedsAccess() {
        #expect(RemoteCommand.recenter.needsAccessibility(in: .airMouse))
    }

    @Test func inputCommandsNeedAccess() {
        let commands: [RemoteCommand] = [.slide(.next), .blackScreen, .click(.left), .doubleClick]
        for command in commands {
            #expect(command.needsAccessibility(in: .presenter))
            #expect(command.needsAccessibility(in: .airMouse))
        }
    }
}

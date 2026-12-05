import Testing

@testable import MacRemoteKit

struct BluetoothLinkSetupTests {
    @Test func foundStepsGoOn() {
        var setup = BluetoothLinkSetup()
        #expect(setup.servicesDiscovered(found: true) == .discoverCharacteristic)
        #expect(setup.characteristicDiscovered(found: true) == .subscribe)
        #expect(setup.subscriptionChanged(isNotifying: true) == .ready)
    }

    /// A step that fails closes the connection, so that the Mac scans and connects again. Before, the link stayed
    /// off for the whole session.
    @Test func failedStepsDisconnect() {
        var setup = BluetoothLinkSetup()
        #expect(setup.servicesDiscovered(found: false) == .disconnect)
        #expect(setup.characteristicDiscovered(found: false) == .disconnect)
        #expect(setup.subscriptionChanged(isNotifying: false) == .disconnect)
    }

    /// The wait before the next scan grows after each lost connection, so that a phone that always fails does not
    /// keep the radio busy.
    @Test func waitGrowsAfterEachLoss() {
        var setup = BluetoothLinkSetup()
        #expect(setup.connectionLost() == .milliseconds(500))
        #expect(setup.connectionLost() == .seconds(1))
        #expect(setup.connectionLost() == .seconds(2))
    }

    @Test func readyLinkStartsTheWaitAgain() {
        var setup = BluetoothLinkSetup()
        _ = setup.connectionLost()
        _ = setup.connectionLost()
        _ = setup.subscriptionChanged(isNotifying: true)
        #expect(setup.connectionLost() == .milliseconds(500))
    }
}

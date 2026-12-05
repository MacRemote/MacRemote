/// The steps of the Mac's Bluetooth motion link after it connects to the phone.
///
/// Each step that fails closes the connection. Then the Mac scans again after ``connectionLost()``, and the link
/// can come back in the same session. Make a new value for each session.
public struct BluetoothLinkSetup: Sendable {
    public enum Step: Equatable, Sendable {
        case discoverCharacteristic
        case subscribe
        /// The Mac gets the motion notifications.
        case ready
        /// Close the connection. The disconnect then starts the next scan.
        case disconnect
    }

    private var reconnect = ReconnectPolicy()

    public init() {}

    public mutating func servicesDiscovered(found: Bool) -> Step {
        found ? .discoverCharacteristic : .disconnect
    }

    public mutating func characteristicDiscovered(found: Bool) -> Step {
        found ? .subscribe : .disconnect
    }

    public mutating func subscriptionChanged(isNotifying: Bool) -> Step {
        guard isNotifying else { return .disconnect }
        reconnect.reset()
        return .ready
    }

    /// The connection failed or closed. Returns the time to wait before the next scan.
    public mutating func connectionLost() -> Duration {
        reconnect.nextDelay()
    }
}

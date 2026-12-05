/// The Bluetooth LE service that carries motion packets from the phone (peripheral) to the Mac (central).
public enum BluetoothMotion {
    public static let serviceUUID = "FDB1B02C-6732-4341-AD97-38B989284233"
    /// The notify characteristic. Each notification is one motion packet.
    public static let characteristicUUID = "10BE66D7-1A44-4E65-8495-DF60B2C06EB1"
    /// A link that cannot send one motion packet in one notification gets no packets.
    public static let minimumUpdateLength = 49
}

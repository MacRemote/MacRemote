import Foundation

/// The random ID of this device, made once and kept in user defaults.
public enum DeviceIdentity {
    /// Returns the ID under `key`. The first call makes a new UUID and keeps it.
    public static func id(in defaults: UserDefaults = .standard, key: String = "deviceID") -> String {
        if let existing = defaults.string(forKey: key), UUID(uuidString: existing) != nil {
            return existing
        }
        let new = UUID().uuidString
        defaults.set(new, forKey: key)
        return new
    }
}

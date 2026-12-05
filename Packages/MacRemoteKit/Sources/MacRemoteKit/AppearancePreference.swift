/// The appearance that the user picks in Settings. Auto follows the system.
public enum AppearancePreference: String, CaseIterable, Sendable {
    case auto
    case dark
    case light

    /// The user defaults key.
    public static let storageKey = "appearance"
    public static let defaultValue = AppearancePreference.auto

    /// Reads a stored value. A missing or unknown value gives the default.
    public init(stored: String?) {
        self = stored.flatMap(AppearancePreference.init(rawValue:)) ?? .defaultValue
    }

    /// The text for a picker.
    public var title: String {
        switch self {
        case .auto: "Auto"
        case .dark: "Dark"
        case .light: "Light"
        }
    }
}

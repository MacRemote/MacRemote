import Testing

@testable import MacRemoteKit

@Test func appearanceDefaults() {
    #expect(AppearancePreference.defaultValue == .auto)
    #expect(AppearancePreference.storageKey == "appearance")
    #expect(AppearancePreference.allCases.map(\.rawValue) == ["auto", "dark", "light"])
}

@Test func appearanceFromStoredValue() {
    #expect(AppearancePreference(stored: "dark") == .dark)
    #expect(AppearancePreference(stored: nil) == .auto)
    #expect(AppearancePreference(stored: "unknown") == .auto)
}

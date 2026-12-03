import ApplicationServices

/// The macOS Accessibility permission. MacRemote needs it to send mouse and key events.
enum AccessibilityAccess {
    /// True when the user granted Accessibility access to MacRemote.
    static var isGranted: Bool { AXIsProcessTrusted() }

    /// Shows the system prompt that opens the Accessibility settings.
    static func request() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }
}

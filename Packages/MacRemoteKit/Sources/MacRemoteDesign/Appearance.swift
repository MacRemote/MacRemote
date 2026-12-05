import MacRemoteKit
import SwiftUI

#if canImport(AppKit) && !canImport(UIKit)
    import AppKit
#endif

extension AppearancePreference {
    /// The color scheme for `preferredColorScheme`. Auto gives `nil`, so the system decides.
    public var colorScheme: ColorScheme? {
        switch self {
        case .auto: nil
        case .dark: .dark
        case .light: .light
        }
    }
}

#if canImport(AppKit) && !canImport(UIKit)
    extension AppearancePreference {
        /// The appearance for `NSApp.appearance`. Auto gives `nil`, so the system decides.
        @MainActor public var nsAppearance: NSAppearance? {
            switch self {
            case .auto: nil
            case .dark: NSAppearance(named: .darkAqua)
            case .light: NSAppearance(named: .aqua)
            }
        }

        /// Applies the preference to all windows of the app, including the menu bar panel and alerts.
        @MainActor public func applyToApplication() {
            NSApplication.shared.appearance = nsAppearance
        }
    }
#endif

import MacRemoteDesign
import MacRemoteKit
import SwiftUI
import UIKit

@main
struct MacRemoteApp: App {
    @AppStorage(AppearancePreference.storageKey) private var appearance = AppearancePreference.defaultValue

    init() {
        MRFont.register()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .onAppear { InterfaceStyle.apply(appearance) }
                .onChange(of: appearance) { _, newValue in InterfaceStyle.apply(newValue) }
                .tint(Color.mr.accent)
                .font(.mrBody)
        }
    }
}

/// Applies the appearance preference to all windows of the app.
///
/// `preferredColorScheme(nil)` does not always return a window to the system appearance after an override,
/// so the app sets the window's interface style directly. Sheets follow their window.
@MainActor
enum InterfaceStyle {
    static func apply(_ preference: AppearancePreference) {
        let style: UIUserInterfaceStyle =
            switch preference {
            case .auto: .unspecified
            case .dark: .dark
            case .light: .light
            }
        for scene in UIApplication.shared.connectedScenes {
            for window in (scene as? UIWindowScene)?.windows ?? [] {
                window.overrideUserInterfaceStyle = style
            }
        }
    }
}

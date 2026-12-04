import MacRemoteDesign
import MacRemoteKit
import SwiftUI

@main
struct MacRemoteApp: App {
    @AppStorage(AppearancePreference.storageKey) private var appearance = AppearancePreference.defaultValue

    init() {
        MRFont.register()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(appearance.colorScheme)
                .tint(Color.mr.accent)
                .font(.mrBody)
        }
    }
}

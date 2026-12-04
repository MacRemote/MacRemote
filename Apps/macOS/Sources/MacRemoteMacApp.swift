import MacRemoteDesign
import MacRemoteKit
import SwiftUI

@main
struct MacRemoteMacApp: App {
    @State private var server: RemoteServer
    @AppStorage(AppearancePreference.storageKey) private var appearance = AppearancePreference.defaultValue

    init() {
        MRFont.register()
        // Apply the stored appearance before the first window shows. The menu bar label also applies it on change.
        AppearancePreference(stored: UserDefaults.standard.string(forKey: AppearancePreference.storageKey))
            .applyToApplication()
        let server = RemoteServer(injector: InputInjector())
        server.start()
        _server = State(initialValue: server)
    }

    var body: some Scene {
        MenuBarExtra {
            MenuPanel(server: server)
        } label: {
            // The label lives as long as the app, so it applies the appearance at start and on each change.
            Image(nsImage: MenuBarIcon.image(connected: server.status.isConnected))
                .onAppear { appearance.applyToApplication() }
                .onChange(of: appearance) { _, newValue in newValue.applyToApplication() }
        }
        .menuBarExtraStyle(.window)
    }
}

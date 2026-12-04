import AppKit
import MacRemoteDesign
import MacRemoteKit
import SwiftUI

@main
struct MacRemoteMacApp: App {
    @State private var server: RemoteServer
    @State private var pairing: PairingService
    @State private var overlay: OverlayController
    @AppStorage(AppearancePreference.storageKey) private var appearance = AppearancePreference.defaultValue

    init() {
        MRFont.register()
        // Apply the stored appearance before the first window shows. The menu bar label also applies it on change.
        AppearancePreference(stored: UserDefaults.standard.string(forKey: AppearancePreference.storageKey))
            .applyToApplication()
        let macID = DeviceIdentity.id(key: "macID")
        let macName = Host.current().localizedName ?? "Mac"
        let server = RemoteServer(
            injector: InputInjector(), tracker: PresentationTracker(), store: KeychainPairingStore(), macID: macID,
            macName: macName)
        server.start()
        let pairing = PairingService(macID: macID, macName: macName)
        pairing.onPaired = { [weak server] record in server?.addPairing(record) }
        let overlay = OverlayController(server: server)
        // Open the panels after the app finished its launch, when the screens are known.
        Task { @MainActor in overlay.start() }
        _overlay = State(initialValue: overlay)
        _server = State(initialValue: server)
        _pairing = State(initialValue: pairing)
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

        Window("Pair New iPhone", id: PairingWindow.id) {
            PairingWindow(service: pairing, macName: server.macName)
        }
        .windowResizability(.contentSize)
        .defaultPosition(.center)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
    }
}

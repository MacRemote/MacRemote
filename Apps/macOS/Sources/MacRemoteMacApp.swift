import AppKit
import MacRemoteDesign
import MacRemoteKit
import SwiftUI

@main
struct MacRemoteMacApp: App {
    @State private var server: RemoteServer
    @State private var pairing: PairingService
    @State private var overlay: OverlayController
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
        pairing.onPaired = { [weak server] record in server?.addPairing(record) ?? false }
        pairing.onAllowed = { [weak server] record in server?.allowPairing(record) }
        pairing.onRefused = { [weak server] deviceID in server?.refusePairing(deviceID: deviceID) }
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
            MenuBarLabel(server: server)
        }
        .menuBarExtraStyle(.window)

        Window("Pair New iPhone", id: PairingWindow.id) {
            PairingWindow(service: pairing, macName: server.macName)
        }
        .windowResizability(.contentSize)
        .defaultPosition(.center)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)

        Window("Set Up MacRemote", id: SetupWindow.id) {
            SetupWindow()
        }
        .windowResizability(.contentSize)
        .defaultPosition(.center)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
    }
}

/// The menu bar icon. It lives as long as the app, so it applies the appearance at start and on each change,
/// and it opens the setup checklist at launch when needed.
private struct MenuBarLabel: View {
    let server: RemoteServer
    @AppStorage(AppearancePreference.storageKey) private var appearance = AppearancePreference.defaultValue
    @Environment(\.openWindow) private var openWindow
    /// The label can appear again, for example when a display is added. The checklist opens once per launch.
    private static var didCheckSetup = false

    var body: some View {
        Image(nsImage: MenuBarIcon.image(connected: server.status.isConnected))
            .onAppear {
                appearance.applyToApplication()
                defer { Self.didCheckSetup = true }
                if !Self.didCheckSetup, SetupWindow.isNeeded {
                    openWindow(id: SetupWindow.id)
                    NSApplication.shared.activate()
                }
            }
            .onChange(of: appearance) { _, newValue in newValue.applyToApplication() }
    }
}

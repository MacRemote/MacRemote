import SwiftUI

struct ContentView: View {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            switch model.screen {
            case .intro:
                IntroView()
            case .nearby:
                NearbyView()
            case .pairing(_, let macName):
                PairingView(macName: macName)
            case .session:
                switch model.mode {
                case .presenter: PresenterView()
                case .airMouse: PrototypeControlView()
                }
            }
        }
        .environment(model)
        .onChange(of: model.isSessionScreen, initial: true) { _, isSession in
            // One owner for the idle timer: the screen stays awake on both session screens.
            UIApplication.shared.isIdleTimerDisabled = isSession
        }
        .onChange(of: scenePhase) { _, phase in
            model.scenePhaseChanged(isActive: phase == .active)
        }
    }
}

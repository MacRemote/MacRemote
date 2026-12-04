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
        .onChange(of: scenePhase) { _, phase in
            model.scenePhaseChanged(isActive: phase == .active)
        }
    }
}

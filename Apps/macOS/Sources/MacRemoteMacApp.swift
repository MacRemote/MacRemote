import SwiftUI

@main
struct MacRemoteMacApp: App {
    @State private var server: RemoteServer

    init() {
        let server = RemoteServer(injector: InputInjector())
        server.start()
        _server = State(initialValue: server)
    }

    var body: some Scene {
        MenuBarExtra("MacRemote", systemImage: "dot.radiowaves.left.and.right") {
            MenuPanel(server: server)
        }
        .menuBarExtraStyle(.window)
    }
}

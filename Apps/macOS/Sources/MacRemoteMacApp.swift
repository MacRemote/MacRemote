import AppKit
import MacRemoteKit
import SwiftUI

@main
struct MacRemoteMacApp: App {
    var body: some Scene {
        MenuBarExtra("MacRemote", systemImage: "dot.radiowaves.left.and.right") {
            Text("Protocol v\(MacRemoteKit.protocolVersion)")
            Divider()
            Button("Quit MacRemote") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
        }
    }
}

import MacRemoteKit
import SwiftUI

struct ContentView: View {
    var body: some View {
        VStack(spacing: 8) {
            Text("MacRemote")
                .font(.largeTitle.bold())
            Text("Protocol v\(MacRemoteKit.protocolVersion)")
                .foregroundStyle(.secondary)
        }
    }
}

#Preview {
    ContentView()
}

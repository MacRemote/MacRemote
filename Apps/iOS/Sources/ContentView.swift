import SwiftUI

struct ContentView: View {
    @State private var browser = MacBrowser()
    @State private var client = RemoteClient()

    var body: some View {
        if client.status == .connected {
            PrototypeControlView(client: client)
        } else {
            ConnectView(browser: browser, client: client)
        }
    }
}

#Preview {
    ContentView()
}

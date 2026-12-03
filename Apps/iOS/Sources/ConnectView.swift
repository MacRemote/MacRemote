import Network
import SwiftUI

/// Finds a Mac and connects to it with the passcode from the Mac menu bar.
struct ConnectView: View {
    let browser: MacBrowser
    let client: RemoteClient
    @State private var selected: NWEndpoint?
    @State private var passcode = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Nearby Macs") {
                    if browser.macs.isEmpty {
                        Label("Looking for Macs. Open MacRemote on your Mac.", systemImage: "magnifyingglass")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(browser.macs, id: \.self) { endpoint in
                        Button {
                            selected = endpoint
                        } label: {
                            HStack {
                                Label(MacBrowser.displayName(of: endpoint), systemImage: "laptopcomputer")
                                Spacer()
                                if selected == endpoint {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }

                Section("Passcode") {
                    TextField("6 digits from the Mac menu bar", text: $passcode)
                        .keyboardType(.numberPad)
                        .font(.title2.monospacedDigit())
                        .onChange(of: passcode) { _, newValue in
                            let digits = String(newValue.filter(\.isNumber).prefix(6))
                            if digits != newValue { passcode = digits }
                        }
                }

                Section {
                    Button("Connect") {
                        if let selected { client.connect(to: selected, passcode: passcode) }
                    }
                    .disabled(selected == nil || passcode.count != 6 || client.status == .connecting)
                } footer: {
                    statusText
                }
            }
            .navigationTitle("Connect to Mac")
        }
        .onAppear { browser.start() }
        .onDisappear { browser.stop() }
    }

    @ViewBuilder private var statusText: some View {
        switch client.status {
        case .connecting:
            Text("Connecting…")
        case .failed(let reason):
            Text(reason).foregroundStyle(.red)
        case .idle, .connected:
            EmptyView()
        }
    }
}

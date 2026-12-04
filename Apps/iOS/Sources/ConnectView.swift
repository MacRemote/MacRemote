import MacRemoteDesign
import Network
import SwiftUI

/// Finds a Mac and connects to it with the passcode from the Mac menu bar.
struct ConnectView: View {
    let browser: MacBrowser
    let client: RemoteClient
    @State private var selected: NWEndpoint?
    @State private var passcode = ""
    @State private var showsSettings = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack {
                    Spacer()
                    Button {
                        showsSettings = true
                    } label: {
                        Image(systemName: "gearshape").foregroundStyle(Color.mr.text2)
                    }
                    .accessibilityLabel("Settings")
                }

                Wordmark()
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 8)

                VStack(alignment: .leading, spacing: 10) {
                    MRSectionLabel("pair with")
                    if browser.macs.isEmpty {
                        HStack(spacing: 10) {
                            ProgressView().controlSize(.small)
                            Text("Looking for Macs. Open MacRemote on your Mac.")
                                .font(.mrSmall)
                                .foregroundStyle(Color.mr.text2)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .mrCard()
                    }
                    ForEach(browser.macs, id: \.self) { endpoint in
                        macRow(endpoint)
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    MRSectionLabel("passcode")
                    TextField("", text: $passcode, prompt: Text("000000").foregroundStyle(Color.mr.text3))
                        .keyboardType(.numberPad)
                        .mrCodeStyle()
                        .foregroundStyle(Color.mr.text)
                        .multilineTextAlignment(.center)
                        .padding(.vertical, 10)
                        .mrCard()
                        .onChange(of: passcode) { _, newValue in
                            let digits = String(newValue.filter(\.isNumber).prefix(6))
                            if digits != newValue { passcode = digits }
                        }
                    Text("Six digits from the MacRemote menu on your Mac.")
                        .font(.mrSmall)
                        .foregroundStyle(Color.mr.text3)
                }

                VStack(spacing: 10) {
                    Button("Connect") {
                        if let selected { client.connect(to: selected, passcode: passcode) }
                    }
                    .buttonStyle(MRButtonStyle(.primary))
                    .disabled(selected == nil || passcode.count != 6 || client.status == .connecting)
                    statusText
                }
            }
            .padding(20)
        }
        .background(Color.mr.background.ignoresSafeArea())
        .sheet(isPresented: $showsSettings) { SettingsView() }
        .onAppear { browser.start() }
        .onDisappear { browser.stop() }
    }

    private func macRow(_ endpoint: NWEndpoint) -> some View {
        Button {
            selected = endpoint
        } label: {
            HStack(spacing: 12) {
                StatusDot(color: selected == endpoint ? Color.mr.accent : Color.mr.text3)
                Text(MacBrowser.displayName(of: endpoint)).foregroundStyle(Color.mr.text)
                Spacer()
                Image(systemName: "laptopcomputer").foregroundStyle(Color.mr.text3)
            }
            .padding(14)
            .mrCard()
            .overlay {
                if selected == endpoint {
                    RoundedRectangle(cornerRadius: 12).strokeBorder(Color.mr.accent, lineWidth: 1)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected == endpoint ? .isSelected : [])
    }

    @ViewBuilder private var statusText: some View {
        switch client.status {
        case .connecting:
            Text("Connecting…").font(.mrSmall).foregroundStyle(Color.mr.text2)
        case .failed(let reason):
            Text(reason).font(.mrSmall).foregroundStyle(Color.mr.danger)
        case .idle, .connected:
            EmptyView()
        }
    }
}

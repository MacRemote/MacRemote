import MacRemoteDesign
import SwiftUI

/// Lists the Macs near the iPhone. A paired Mac connects. Another Mac starts pairing.
struct NearbyView: View {
    @Environment(AppModel.self) private var model
    @State private var showsSettings = false
    @State private var showsInstallHint = false

    private static let website = URL(string: "https://macremote.github.io")!

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack {
                    Spacer()
                    SettingsButton { showsSettings = true }
                }

                Wordmark()
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 8)

                VStack(alignment: .leading, spacing: 10) {
                    MRSectionLabel("pair with")
                    if model.browser.macs.isEmpty {
                        emptyState
                    }
                    ForEach(model.browser.macs) { mac in
                        macRow(mac)
                    }
                }

                if let status = statusText {
                    Text(status).font(.mrSmall).foregroundStyle(Color.mr.text2)
                }
                if let notice = model.notice {
                    Text(notice).font(.mrSmall).foregroundStyle(Color.mr.danger)
                }
            }
            .padding(20)
        }
        .background(Color.mr.background.ignoresSafeArea())
        .sheet(isPresented: $showsSettings) { SettingsView() }
        .task {
            try? await Task.sleep(for: .seconds(8))
            showsInstallHint = true
        }
    }

    private var statusText: String? {
        guard model.client.status == .connecting, let id = model.targetMacID else { return nil }
        let name = model.paired.first { $0.id == id }?.name ?? "the Mac"
        return "Connecting to \(name)…"
    }

    @ViewBuilder private var emptyState: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Text("Looking for Macs…").font(.mrSmall).foregroundStyle(Color.mr.text2)
            }
            if showsInstallHint {
                Text("Install MacRemote on your Mac, then open it.")
                    .font(.mrSmall)
                    .foregroundStyle(Color.mr.text2)
                Link("macremote.github.io", destination: Self.website)
                    .mrLabelStyle()
                    .foregroundStyle(Color.mr.accent)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mrCard()
    }

    private func macRow(_ mac: NearbyMac) -> some View {
        let isPaired = model.isPaired(mac)
        return Button {
            model.choose(mac)
        } label: {
            HStack(spacing: 12) {
                StatusDot(color: isPaired ? Color.mr.accent : Color.mr.text3)
                Text(mac.name).foregroundStyle(Color.mr.text).lineLimit(1)
                Spacer()
                if isPaired {
                    Text("Paired").mrLabelStyle().foregroundStyle(Color.mr.accent)
                } else {
                    Image(systemName: "laptopcomputer").foregroundStyle(Color.mr.text3)
                }
            }
            .padding(14)
            .contentShape(Rectangle())
            .mrCard()
        }
        .buttonStyle(.plain)
        .accessibilityHint(isPaired ? "Connects to this Mac" : "Pairs with this Mac")
    }
}

/// The gear button that opens Settings, with a 44-point tap area.
struct SettingsButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "gearshape")
                .foregroundStyle(Color.mr.text2)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Settings")
    }
}

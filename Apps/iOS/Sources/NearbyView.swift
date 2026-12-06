import MacRemoteDesign
import SwiftUI

/// Lists the Macs near the iPhone. A paired Mac connects. Another Mac starts pairing.
struct NearbyView: View {
    @Environment(AppModel.self) private var model
    @State private var showsSettings = false
    @State private var showsInstallHint = false

    private static let website = URL(string: "https://macremote.github.io")!

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Wordmark()
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 12)
                        .listRowBackground(Color.clear)
                }

                Section {
                    if model.browser.macs.isEmpty {
                        emptyState
                    }
                    ForEach(model.browser.macs) { mac in
                        macRow(mac)
                    }
                } header: {
                    Text("Pair With")
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        if let status = statusText {
                            HStack {
                                Text(status)
                                Spacer()
                                Button("Cancel") { model.disconnect() }.font(.footnote.weight(.semibold))
                            }
                        }
                        if let notice = model.notice {
                            Text(notice).foregroundStyle(.red)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Settings", systemImage: "gearshape") { showsSettings = true }
                }
            }
        }
        .sheet(isPresented: $showsSettings) { SettingsView() }
        .task {
            try? await Task.sleep(for: .seconds(8))
            showsInstallHint = true
        }
    }

    /// The session attempt in progress, also between retries. The session screen replaces this screen when the
    /// session opens.
    private var statusText: String? {
        guard let id = model.targetMacID else { return nil }
        let name = model.paired.first { $0.id == id }?.name ?? "the Mac"
        return "Connecting to \(name)…"
    }

    @ViewBuilder private var emptyState: some View {
        HStack(spacing: 10) {
            ProgressView()
            Text("Looking for Macs…").foregroundStyle(.secondary)
        }
        if showsInstallHint {
            VStack(alignment: .leading, spacing: 6) {
                Text("Install MacRemote on your Mac, then open it.").font(.footnote).foregroundStyle(.secondary)
                Link("macremote.github.io", destination: Self.website).font(.footnote)
            }
        }
    }

    private func macRow(_ mac: NearbyMac) -> some View {
        let isPaired = model.isPaired(mac)
        return Button {
            model.choose(mac)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "laptopcomputer").foregroundStyle(.secondary)
                Text(mac.name).foregroundStyle(.primary).lineLimit(1)
                Spacer()
                if isPaired {
                    Text("Paired").font(.subheadline).foregroundStyle(Color.mr.accent)
                }
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .accessibilityHint(isPaired ? "Connects to this Mac" : "Pairs with this Mac")
    }
}

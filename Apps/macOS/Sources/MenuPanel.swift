import AppKit
import MacRemoteDesign
import MacRemoteKit
import SwiftUI

/// The content of the menu bar panel.
struct MenuPanel: View {
    let server: RemoteServer
    @State private var isAccessGranted = AccessibilityAccess.isGranted
    @AppStorage(AppearancePreference.storageKey) private var appearance = AppearancePreference.defaultValue

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Wordmark()
                .frame(height: 20)
                .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 8) {
                StatusDot(color: statusColor)
                Text(statusText).foregroundStyle(Color.mr.text)
            }

            VStack(alignment: .leading, spacing: 6) {
                MRSectionLabel("passcode")
                Text(spacedPasscode)
                    .font(.mr(30, weight: .medium))
                    .monospacedDigit()
                    .tracking(5)
                    .foregroundStyle(Color.mr.text)
                    .textSelection(.enabled)
            }

            if !isAccessGranted {
                HStack {
                    Text("Accessibility access is off").font(.mrSmall).foregroundStyle(Color.mr.danger)
                    Spacer()
                    Button("Grant") { AccessibilityAccess.request() }
                        .buttonStyle(MRButtonStyle(.primary))
                        .fixedSize()
                }
                .padding(10)
                .mrCard(cornerRadius: 9)
            }

            VStack(alignment: .leading, spacing: 6) {
                MRSectionLabel("appearance")
                Picker("Appearance", selection: $appearance) {
                    ForEach(AppearancePreference.allCases, id: \.self) { option in
                        Text(option.title).tag(option)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .onChange(of: appearance) { _, newValue in newValue.applyToApplication() }
            }

            Rectangle().fill(Color.mr.line).frame(height: 1)

            Button("Quit MacRemote") { NSApplication.shared.terminate(nil) }
                .buttonStyle(MRButtonStyle(.ghost))
                .keyboardShortcut("q")
        }
        .font(.mrBody)
        .padding(16)
        .frame(width: 300)
        .background(Color.mr.background)
        .task {
            // Accessibility access changes in System Settings, so check it again while the panel is open.
            while !Task.isCancelled {
                isAccessGranted = AccessibilityAccess.isGranted
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private var spacedPasscode: String {
        "\(server.passcode.prefix(3)) \(server.passcode.suffix(3))"
    }

    private var statusText: String {
        switch server.status {
        case .starting: "Starting…"
        case .waiting: "Waiting for iPhone"
        case .connected(let deviceName): "Connected to \(deviceName)"
        case .failed(let reason): "Error: \(reason)"
        }
    }

    private var statusColor: Color {
        switch server.status {
        case .connected: Color.mr.accent
        case .failed: Color.mr.danger
        case .starting, .waiting: Color.mr.text3
        }
    }
}

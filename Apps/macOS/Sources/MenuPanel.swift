import AppKit
import MacRemoteDesign
import MacRemoteKit
import SwiftUI

/// The content of the menu bar panel.
struct MenuPanel: View {
    let server: RemoteServer
    @State private var isAccessGranted = AccessibilityAccess.isGranted
    @AppStorage(AppearancePreference.storageKey) private var appearance = AppearancePreference.defaultValue
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Wordmark()
                .frame(height: 20)
                .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 8) {
                StatusDot(color: statusColor)
                Text(statusText).foregroundStyle(Color.mr.text)
            }

            if !server.standbyDevices.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    MRSectionLabel("waiting")
                    ForEach(server.standbyDevices) { device in
                        Button("Switch to \(device.name)") { server.switchTo(deviceID: device.id) }
                            .buttonStyle(MRButtonStyle(.ghost))
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                MRSectionLabel("paired devices")
                if server.pairedDevices.isEmpty {
                    Text("No iPhone is paired.").font(.mrSmall).foregroundStyle(Color.mr.text3)
                }
                ForEach(server.pairedDevices) { device in
                    HStack {
                        Text(device.name).lineLimit(1)
                        Spacer()
                        Button("Remove") { server.removePairing(deviceID: device.id) }
                            .buttonStyle(.plain)
                            .mrLabelStyle()
                            .foregroundStyle(Color.mr.danger)
                    }
                }
                Button("Pair New iPhone…") {
                    openWindow(id: PairingWindow.id)
                    NSApplication.shared.activate()
                }
                .buttonStyle(MRButtonStyle(.primary))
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

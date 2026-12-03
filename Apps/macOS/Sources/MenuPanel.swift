import AppKit
import SwiftUI

/// The content of the menu bar panel.
struct MenuPanel: View {
    let server: RemoteServer
    @State private var isAccessGranted = AccessibilityAccess.isGranted

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(statusText, systemImage: statusSymbol)
                .font(.headline)

            VStack(alignment: .leading, spacing: 2) {
                Text("Passcode")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(spacedPasscode)
                    .font(.system(size: 28, weight: .semibold, design: .monospaced))
                    .textSelection(.enabled)
            }

            HStack {
                Text("Accessibility access")
                Spacer()
                if isAccessGranted {
                    Text("Granted").foregroundStyle(.green)
                } else {
                    Button("Grant…") { AccessibilityAccess.request() }
                }
            }

            Divider()

            Button("Quit MacRemote") { NSApplication.shared.terminate(nil) }
                .keyboardShortcut("q")
        }
        .padding()
        .frame(width: 280)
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

    private var statusSymbol: String {
        switch server.status {
        case .connected: "iphone.radiowaves.left.and.right"
        case .failed: "exclamationmark.triangle"
        case .starting, .waiting: "iphone"
        }
    }
}

import AppKit
import MacRemoteDesign
import SwiftUI

/// The first-launch checklist. It opens on the first launch, and at launch while Accessibility access is off.
struct SetupWindow: View {
    static let id = "setup"
    static let completedKey = "hasCompletedSetup"

    /// True when the checklist must open at launch.
    static var isNeeded: Bool {
        !UserDefaults.standard.bool(forKey: completedKey) || !AccessibilityAccess.isGranted
    }

    @State private var isAccessGranted = AccessibilityAccess.isGranted
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Set Up MacRemote").font(.title2.bold())

            item(1, done: isAccessGranted, title: "Accessibility access") {
                Text("MacRemote needs it to change slides and to move the pointer.")
                if !isAccessGranted {
                    Button("Grant Access…") { AccessibilityAccess.request() }
                        .buttonStyle(.glassProminent)
                        .fixedSize()
                }
            }

            item(2, done: nil, title: "Local network") {
                Text("Click Allow when macOS asks. The iPhone finds the Mac on the local network.")
            }

            item(3, done: LoginItem.isEnabled, title: "Open at login") {
                LoginItemToggle(title: "Open MacRemote at login")
            }

            item(4, done: nil, title: "Pair your iPhone") {
                Text("Now open MacRemote on your iPhone.")
                Button("Pair New iPhone…") {
                    openWindow(id: PairingWindow.id)
                    NSApplication.shared.activate()
                }
                .buttonStyle(.glass)
                .fixedSize()
            }

            HStack {
                Spacer()
                Button("Done") {
                    UserDefaults.standard.set(true, forKey: Self.completedKey)
                    dismissWindow(id: Self.id)
                }
                .buttonStyle(.glassProminent)
                .keyboardShortcut(.defaultAction)
                .fixedSize()
            }
        }
        .padding(24)
        .frame(width: 420)
        .task {
            // The user grants access in System Settings, so check it again each second.
            while !Task.isCancelled {
                isAccessGranted = AccessibilityAccess.isGranted
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func item(
        _ number: Int, done: Bool?, title: String, @ViewBuilder content: () -> some View
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                Circle().strokeBorder(done == true ? AnyShapeStyle(.tint) : AnyShapeStyle(.separator), lineWidth: 1)
                if done == true {
                    Image(systemName: "checkmark").foregroundStyle(.tint)
                } else {
                    Text("\(number)").font(.footnote).foregroundStyle(.secondary)
                }
            }
            .frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.headline)
                content()
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

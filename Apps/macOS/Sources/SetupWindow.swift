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
    @State private var opensAtLogin = LoginItem.isEnabled
    @State private var loginError: String?
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Set Up MacRemote").font(.mrTitle).foregroundStyle(Color.mr.text)

            item(1, done: isAccessGranted, title: "Accessibility access") {
                Text("MacRemote needs it to change slides and to move the pointer.")
                if !isAccessGranted {
                    Button("Grant Access…") { AccessibilityAccess.request() }
                        .buttonStyle(MRButtonStyle(.primary))
                        .fixedSize()
                }
            }

            item(2, done: nil, title: "Local network") {
                Text("Click Allow when macOS asks. The iPhone finds the Mac on the local network.")
            }

            item(3, done: opensAtLogin, title: "Open at login") {
                Toggle("Open MacRemote at login", isOn: $opensAtLogin)
                    .onChange(of: opensAtLogin) { _, enabled in
                        loginError = LoginItem.set(enabled)
                        opensAtLogin = LoginItem.isEnabled
                    }
                if let loginError {
                    Text(loginError).foregroundStyle(Color.mr.danger)
                }
            }

            item(4, done: nil, title: "Pair your iPhone") {
                Text("Now open MacRemote on your iPhone.")
                Button("Pair New iPhone…") {
                    openWindow(id: PairingWindow.id)
                    NSApplication.shared.activate()
                }
                .buttonStyle(MRButtonStyle(.ghost))
                .fixedSize()
            }

            HStack {
                Spacer()
                Button("Done") {
                    UserDefaults.standard.set(true, forKey: Self.completedKey)
                    dismissWindow(id: Self.id)
                }
                .buttonStyle(MRButtonStyle(.primary))
                .fixedSize()
            }
        }
        .font(.mrBody)
        .padding(24)
        .frame(width: 420)
        .background(Color.mr.background)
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
                Circle().strokeBorder(done == true ? Color.mr.accent : Color.mr.line, lineWidth: 1)
                if done == true {
                    Image(systemName: "checkmark").foregroundStyle(Color.mr.accent)
                } else {
                    Text("\(number)").font(.mrSmall).foregroundStyle(Color.mr.text2)
                }
            }
            .frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).foregroundStyle(Color.mr.text)
                content()
                    .font(.mrSmall)
                    .foregroundStyle(Color.mr.text2)
            }
        }
    }
}

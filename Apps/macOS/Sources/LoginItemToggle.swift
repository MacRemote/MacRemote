import MacRemoteDesign
import SwiftUI

/// The Open at Login switch. It reads the system state each time, so a refused change does not undo itself.
struct LoginItemToggle: View {
    let title: String
    @State private var error: String?
    @State private var revision = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            let _ = revision
            Toggle(
                title,
                isOn: Binding(
                    get: { LoginItem.isEnabled },
                    set: { enabled in
                        error = LoginItem.set(enabled)
                        revision += 1
                    })
            )
            .disabled(LoginItem.needsApproval)
            if LoginItem.needsApproval {
                HStack {
                    Text("Approve MacRemote in Login Items.").font(.mrSmall).foregroundStyle(Color.mr.text2)
                    Button("Open Settings") { LoginItem.openSystemSettings() }
                        .buttonStyle(.link)
                }
            }
            if let error {
                Text(error).font(.mrSmall).foregroundStyle(Color.mr.danger)
            }
        }
    }
}

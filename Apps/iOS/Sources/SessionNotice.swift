import MacRemoteDesign
import SwiftUI

/// A notice over the surface while this iPhone cannot control the Mac: in use by another iPhone, or reconnecting.
struct SessionNotice: View {
    @Environment(AppModel.self) private var model
    let macName: String

    var body: some View {
        if case .inUse(let name) = model.client.status {
            notice("\(macName) is in use by \(name).", showsProgress: false)
        } else if model.isReconnecting || !model.client.isConnected {
            notice("Reconnecting…", showsProgress: true)
        }
    }

    private func notice(_ text: String, showsProgress: Bool) -> some View {
        VStack(spacing: 14) {
            if showsProgress { ProgressView() }
            Text(text).multilineTextAlignment(.center).foregroundStyle(Color.mr.text)
            Button("Cancel") { model.disconnect() }
                .buttonStyle(MRButtonStyle(.ghost))
                .frame(maxWidth: 160)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.mr.background2.opacity(0.92), in: RoundedRectangle(cornerRadius: 16))
    }
}

extension AppModel {
    /// The name of the Mac of the session.
    var sessionMacName: String {
        if case .connected(let name) = client.status { return name }
        return paired.first { $0.id == targetMacID }?.name ?? "Mac"
    }
}
